import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// 本地 HTTP 服务器，向 WebView 提供字典文件
/// WebView 通过 fetch('http://localhost:PORT/dict.mdx') 获取 Blob
class DictHttpServer {
  HttpServer? _server;
  int? _port;

  // 内存缓存：path -> bytes
  final _files = <String, Uint8List>{};

  int? get port => _port;
  bool get isRunning => _server != null;

  /// 启动服务器（自动选空闲端口）
  Future<void> start() async {
    if (_server != null) return;

    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _port = _server!.port;

    _server!.listen((HttpRequest request) async {
      final path = request.uri.path;
      // 去掉前导 /
      final key = path.startsWith('/') ? path.substring(1) : path;

      if (_files.containsKey(key)) {
        final bytes = _files[key]!;
        request.response.headers.set('Content-Type', 'application/octet-stream');
        request.response.headers.set('Content-Length', bytes.length.toString());
        request.response.add(bytes);
        await request.response.close();
      } else {
        request.response.statusCode = 404;
        await request.response.close();
      }
    });
  }

  /// 注册一个字典文件（路径作为 key）
  void registerFile(String path, Uint8List bytes) {
    // 规范化路径：去掉前导 /
    final key = path.startsWith('/') ? path.substring(1) : path;
    _files[key] = bytes;
    // 同时注册不带路径的文件名
    final fileName = key.split('/').last;
    _files[fileName] = bytes;
  }

  /// 获取字典文件的 URL
  String getFileUrl(String path) {
    final key = path.startsWith('/') ? path.substring(1) : path;
    return 'http://127.0.0.1:$_port/$key';
  }

  /// 关闭服务器
  Future<void> stop() async {
    await _server?.close();
    _server = null;
    _port = null;
    _files.clear();
  }
}
