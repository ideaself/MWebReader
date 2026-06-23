import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'dict_http_server.dart';

/// js-mdict Bridge 服务
///
/// 架构：HTTP 服务器 + fetch
///   1. DictHttpServer 在本地端口提供字典文件
///   2. bridge.ts 用 fetch() 获取 Blob → MDX.create(blob, {lazy:true})
///   3. 结果通过 postMessage 回传 Dart
class JsmdictService {
  static final JsmdictService _instance = JsmdictService._internal();
  factory JsmdictService() => _instance;
  JsmdictService._internal();

  WebViewController? _controller;
  bool _ready = false;
  String? _activeDictId;
  final DictHttpServer _httpServer = DictHttpServer();

  // 请求 ID → Completer
  final _pending = <String, Completer<Map<String, dynamic>>>{};

  int _seq = 0;
  String _nextId() => 'req_${DateTime.now().millisecondsSinceEpoch}_${_seq++}';

  /// 初始化
  Future<void> init() async {
    if (_ready) return;

    // 启动 HTTP 服务器
    await _httpServer.start();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..addJavaScriptChannel('MdictChannel', onMessageReceived: _onMessageReceived);

    // 加载 HTML 页面（包含错误处理）
    await _controller!.loadHtmlString('''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<script>
window.__DICT_SERVER__ = "http://127.0.0.1:${_httpServer.port}";
window.onerror = function(msg, url, line, col, err) {
  console.error('JS ERROR:', msg, 'line:', line, 'col:', col, 'err:', err ? err.message : 'none');
  return false;
};
console.log('HTML loaded, DICT_SERVER:', window.__DICT_SERVER__);
</script>
</head>
<body>
<script src="mdict-bundle.js"></script>
</body>
</html>
''');

    await Future.delayed(const Duration(milliseconds: 500));

    // 注入 JS bundle
    try {
      final bundleJs = await rootBundle.loadString('assets/js/mdict-bundle.js');
      await _controller!.runJavaScript(bundleJs);
      // ignore: avoid_print
      print('[MDICT] bundle injected');
    } catch (e) {
      // ignore: avoid_print
      print('[MDICT] bundle inject error: $e');
    }

    // 确认 bridge 已就绪
    for (int i = 0; i < 10; i++) {
      await Future.delayed(const Duration(milliseconds: 200));
      try {
        final r = await _controller!.runJavaScriptReturningResult('window.MdictBridge.ping()');
        // ignore: avoid_print
        print('[MDICT] ping result[$i]: $r');
        if (r != null && r != 'null' && r.toString().startsWith('pong:')) {
          _ready = true;
          // ignore: avoid_print
          print('[MDICT] init complete, port=${_httpServer.port}');
          break;
        }
      } catch (e) {
        // ignore: avoid_print
        print('[MDICT] ping error[$i]: $e');
      }
    }
  }

  void _onMessageReceived(JavaScriptMessage message) {
    final msg = message.message;
    // ignore: avoid_print
    print('[MDICT Dart] $msg');
    try {
      final data = jsonDecode(msg) as Map<String, dynamic>;
      final id = data['id'] as String?;

      // __init__ 是初始化信号，不需要 Completer
      if (id == '__init__') {
        // ignore: avoid_print
        print('[MDICT] Bridge ready!');
        _ready = true;
        return;
      }

      if (id != null) {
        final completer = _pending.remove(id);
        if (completer != null && !completer.isCompleted) {
          completer.complete(data);
        }
      }
    } catch (_) {}
  }

  /// 加载 MDX（通过 HTTP 服务器）
  Future<Map<String, dynamic>> loadMDX({
    required String id,
    required Uint8List mdxBytes,
    Uint8List? mddBytes,
  }) async {
    if (!_ready || _controller == null) {
      return {'ok': false, 'error': 'Bridge not ready'};
    }

    _activeDictId = id;
    final reqId = _nextId();
    final completer = Completer<Map<String, dynamic>>();
    _pending[reqId] = completer;

    Timer(const Duration(seconds: 300), () {
      if (!completer.isCompleted) {
        _pending.remove(reqId);
        completer.complete({'ok': false, 'error': 'Load timeout after 300s'});
      }
    });

    try {
      // 注册文件到 HTTP 服务器
      _httpServer.registerFile('$id.mdx', mdxBytes);
      if (mddBytes != null) {
        _httpServer.registerFile('$id.mdd', mddBytes);
      }

      final serverUrl = 'http://127.0.0.1:${_httpServer.port}';
      final mddUrl = mddBytes != null ? '"$serverUrl/$id.mdd"' : 'null';

      await _controller!.runJavaScript(
        'window.MdictBridge.loadMDX("$reqId", "$id", "$serverUrl/$id.mdx", $mddUrl);',
      );
    } catch (e) {
      if (!completer.isCompleted) {
        _pending.remove(reqId);
        completer.complete({'ok': false, 'error': e.toString()});
      }
    }

    return completer.future;
  }

  /// 查词
  Future<Map<String, dynamic>> lookup(String word) async {
    if (_activeDictId == null || !_ready) {
      return {'ok': false, 'error': 'No dict loaded'};
    }

    final reqId = _nextId();
    final completer = Completer<Map<String, dynamic>>();
    _pending[reqId] = completer;

    Timer(const Duration(seconds: 30), () {
      if (!completer.isCompleted) {
        _pending.remove(reqId);
        completer.complete({'ok': false, 'error': 'Lookup timeout'});
      }
    });

    final escapedWord = word
        .replaceAll('\\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\r');

    try {
      await _controller!.runJavaScript(
        'window.MdictBridge.lookup("$reqId", "$_activeDictId", "$escapedWord");',
      );
    } catch (e) {
      if (!completer.isCompleted) {
        _pending.remove(reqId);
        completer.complete({'ok': false, 'error': e.toString()});
      }
    }

    return completer.future;
  }

  /// 获取关键词列表（lazy 模式返回空列表）
  Future<List<String>> getKeywordList(String id, {int limit = 100}) async {
    return [];
  }

  Future<void> close() async {
    if (_activeDictId != null && _ready && _controller != null) {
      try {
        final reqId = _nextId();
        final completer = Completer<Map<String, dynamic>>();
        _pending[reqId] = completer;
        Timer(const Duration(seconds: 5), () {
          if (!completer.isCompleted) {
            _pending.remove(reqId);
            completer.complete({'ok': true});
          }
        });
        await _controller!.runJavaScript(
          'window.MdictBridge.closeDict("$reqId", "$_activeDictId");',
        );
        await completer.future.catchError((_) {});
      } catch (_) {}
    }
    _activeDictId = null;
  }

  void dispose() {
    _pending.clear();
    _httpServer.stop();
    _controller = null;
    _ready = false;
  }
}
