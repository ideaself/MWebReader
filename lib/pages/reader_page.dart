import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'dart:async';
import 'dart:convert';
import '../models/history_item.dart';
import '../services/storage_service.dart';
import '../services/translation_service.dart';
import '../services/zhihu_layout_script.dart';
import '../widgets/dictionary_dialog.dart';
import '../widgets/translation_dialog.dart';

class ReaderPage extends StatefulWidget {
  final String url;
  final String title;

  const ReaderPage({
    super.key,
    required this.url,
    required this.title,
  });

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  late WebViewController _controller;
  final _storage = StorageService();
  final _translationService = TranslationService();
  bool _linkModeEnabled = true;
  bool _selectEnabled = true;
  bool _isLoading = true;
  double _progress = 0;
  String _currentUrl = '';
  String _currentTitle = '';
  double _fontSize = 18.0;
  double _lineHeight = 1.6;
  bool _darkMode = false;
  bool _positionRestored = false;
  bool _isTranslating = false;
  bool _showTranslation = false;
  Completer<List<dynamic>>? _translateCompleter;
  DateTime? _readingStartTime;
  Timer? _statsTimer;
  Timer? _cookieFlushTimer;
  bool _articleCounted = false;
  static const MethodChannel _cookieChannel = MethodChannel('mwebreader/cookies');
  bool _desktopMode = false;
  double _zoomLevel = 1.0;
  // 弹层补偿判定调试日志（logcat 过滤 zoomDebug），验证用；稳定后可置 false
  static const bool _kZoomDebugLogs = true;
  // --dart-define=WEBVIEW_DEBUG=true 时打开 WebView 远程调试（adb forward 后用 CDP 查真实页面）
  static const bool _kWebViewDebug = bool.fromEnvironment('WEBVIEW_DEBUG');

  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static const String _jsInjection = r'''
(function() {
  if (window.__readerInjected__) return;
  window.__readerInjected__ = true;

  let selectionTimer = null;
  let currentHighlight = null;
  let longPressTimer = null;
  let longPressTriggered = false;
  let dialogCooldown = 0;

  function removeHighlight() {
    if (currentHighlight) {
      var el = currentHighlight;
      var parent = el.parentNode;
      if (parent) {
        var text = document.createTextNode(el.textContent);
        parent.replaceChild(text, el);
        parent.normalize();
      }
      currentHighlight = null;
    }
  }
  window.__readerRemoveHighlight = removeHighlight;

  function highlightText(textNode, startOffset, endOffset, bgColor, borderColor) {
    removeHighlight();
    var text = textNode.textContent;
    var before = text.substring(0, startOffset);
    var highlighted = text.substring(startOffset, endOffset);
    var after = text.substring(endOffset);
    var parent = textNode.parentNode;
    if (!parent) return;

    var frag = document.createDocumentFragment();
    if (before) frag.appendChild(document.createTextNode(before));
    var span = document.createElement('span');
    span.style.backgroundColor = bgColor;
    span.style.borderLeft = '3px solid ' + borderColor;
    span.style.borderRight = '3px solid ' + borderColor;
    span.style.paddingLeft = '2px';
    span.style.paddingRight = '2px';
    span.style.borderRadius = '2px';
    span.textContent = highlighted;
    frag.appendChild(span);
    if (after) frag.appendChild(document.createTextNode(after));
    parent.replaceChild(frag, textNode);
    currentHighlight = span;
  }

  function getSelectionText() {
    var sel = window.getSelection();
    if (sel && sel.toString().trim().length > 0) {
      return sel.toString().trim();
    }
    return '';
  }

  function getWordAtPoint(x, y) {
    var range = document.caretRangeFromPoint(x, y);
    if (!range) return null;
    var textNode = range.startContainer;
    if (!textNode || textNode.nodeType !== Node.TEXT_NODE) return null;
    var text = textNode.textContent || '';
    var pos = range.startOffset;
    var start = pos;
    while (start > 0 && /[a-zA-Z'\-]/.test(text[start - 1])) start--;
    var end = pos;
    while (end < text.length && /[a-zA-Z'\-]/.test(text[end])) end++;
    if (start >= end) return null;
    var word = text.substring(start, end).replace(/^[^a-zA-Z]+|[^a-zA-Z]+$/g, '');
    return word && word.length > 1 ? {word: word, node: textNode, start: start, end: end} : null;
  }

  function getSentenceAtPoint(x, y) {
    var range = document.caretRangeFromPoint(x, y);
    if (!range) return null;
    var textNode = range.startContainer;
    if (!textNode || textNode.nodeType !== Node.TEXT_NODE) return null;
    var text = textNode.textContent || '';
    var pos = range.startOffset;
    var start = pos;
    // 移除换行符判断，只保留句号、问号、感叹号等真正的句子结束符
    while (start > 0 && !/[.!?\u3002\uff01\uff1f]/.test(text[start - 1])) start--;
    var end = pos;
    while (end < text.length && !/[.!?\u3002\uff01\uff1f]/.test(text[end])) end++;
    if (end < text.length) end++;
    var sentence = text.substring(start, end).trim().replace(/\s+/g, ' ');
    return sentence && sentence.length > 2 ? {sentence: sentence, node: textNode, start: start, end: end} : null;
  }

  // 获取句子周围的上下文（前后各取一个段落）
  function getContextAroundSentence(sentence) {
    var paragraphs = document.querySelectorAll('p, div, li, article, section');
    var contextParts = [];
    var found = false;

    for (var i = 0; i < paragraphs.length; i++) {
      var p = paragraphs[i];
      var pText = (p.innerText || p.textContent || '').trim();

      if (pText.indexOf(sentence) >= 0) {
        found = true;
        // 取前一个段落
        if (i > 0) {
          var prevText = (paragraphs[i - 1].innerText || paragraphs[i - 1].textContent || '').trim();
          if (prevText.length > 10) {
            contextParts.push('[前文] ' + prevText.substring(0, 200));
          }
        }
        // 当前段落
        contextParts.push('[当前] ' + pText);
        // 取后一个段落
        if (i < paragraphs.length - 1) {
          var nextText = (paragraphs[i + 1].innerText || paragraphs[i + 1].textContent || '').trim();
          if (nextText.length > 10) {
            contextParts.push('[后文] ' + nextText.substring(0, 200));
          }
        }
        break;
      }
    }

    if (!found && contextParts.length === 0) {
      contextParts.push('[当前] ' + sentence);
    }

    return contextParts.join('\n\n');
  }

  function sendWord(text) {
    var now = Date.now();
    if (now < dialogCooldown) return;
    dialogCooldown = now + 800;
    ReaderChannel.postMessage(JSON.stringify({type: 'word', text: text}));
  }

  function sendSentence(text, context) {
    var now = Date.now();
    if (now < dialogCooldown) return;
    dialogCooldown = now + 800;
    var msg = {type: 'sentence', text: text};
    if (context) {
      msg.context = context;
    }
    ReaderChannel.postMessage(JSON.stringify(msg));
  }

  document.addEventListener('click', function(e) {
    if (!window.__jumpEnabled__) {
      var target = e.target;
      var anchor = target.tagName === 'A' ? target : (target.closest ? target.closest('a') : null);
      if (anchor) {
        e.preventDefault();
        return false;
      }
    }
  }, true);

  document.addEventListener('click', function(e) {
    if (!window.__selectEnabled__) return;
    if (longPressTriggered) return;
    var selText = getSelectionText();
    if (selText && selText.length > 0 && selText.length < 100) {
      var cleaned = selText.replace(/\s+/g, ' ').trim();
      var isSingleWord = /^[a-zA-Z'\-]+$/.test(cleaned);
      if (isSingleWord) {
        sendWord(cleaned);
      } else {
        var context = getContextAroundSentence(cleaned);
        sendSentence(cleaned, context);
      }
      return;
    }
    var result = getWordAtPoint(e.clientX, e.clientY);
    if (result) {
      highlightText(result.node, result.start, result.end, 'rgba(232, 141, 46, 0.25)', '#E88D2E');
      sendWord(result.word);
    }
  });

  document.addEventListener('contextmenu', function(e) {
    if (!window.__selectEnabled__) return;
    e.preventDefault();
    if (longPressTriggered) return;
    var result = getSentenceAtPoint(e.clientX, e.clientY);
    if (result) {
      highlightText(result.node, result.start, result.end, 'rgba(52, 87, 213, 0.2)', '#E88D2E');
      var context = getContextAroundSentence(result.sentence);
      sendSentence(result.sentence, context);
    }
  });

  document.addEventListener('touchstart', function(e) {
    if (!window.__selectEnabled__) return;
    // 多指触摸不触发（缩放、截屏等手势）
    if (e.touches.length > 1) {
      if (longPressTimer) {
        clearTimeout(longPressTimer);
        longPressTimer = null;
      }
      return;
    }
    var touch = e.touches[0];
    longPressTriggered = false;
    longPressTimer = setTimeout(function() {
      longPressTriggered = true;
      var result = getSentenceAtPoint(touch.clientX, touch.clientY);
      if (result) {
        highlightText(result.node, result.start, result.end, 'rgba(52, 87, 213, 0.2)', '#E88D2E');
        var context = getContextAroundSentence(result.sentence);
        sendSentence(result.sentence, context);
      } else {
        var wordResult = getWordAtPoint(touch.clientX, touch.clientY);
        if (wordResult) {
          highlightText(wordResult.node, wordResult.start, wordResult.end, 'rgba(232, 141, 46, 0.25)', '#E88D2E');
          sendWord(wordResult.word);
        }
      }
    }, 500);
  }, {passive: true});

  document.addEventListener('touchend', function(e) {
    if (longPressTimer) {
      clearTimeout(longPressTimer);
      longPressTimer = null;
    }
    if (longPressTriggered) {
      e.preventDefault();
      e.stopPropagation();
    }
  });

  document.addEventListener('touchmove', function(e) {
    if (longPressTimer) {
      clearTimeout(longPressTimer);
      longPressTimer = null;
    }
  }, {passive: true});

  document.addEventListener('selectionchange', function() {
    if (!window.__selectEnabled__) return;
    if (longPressTriggered) return;
    if (selectionTimer) clearTimeout(selectionTimer);
    selectionTimer = setTimeout(function() {
      var selText = getSelectionText();
      if (selText && selText.length > 0 && selText.length < 200) {
        var cleaned = selText.replace(/\s+/g, ' ').trim();
        var isSingleWord = /^[a-zA-Z'\-]+$/.test(cleaned);
        if (isSingleWord) {
          sendWord(cleaned);
        } else {
          var context = getContextAroundSentence(cleaned);
          sendSentence(cleaned, context);
        }
      }
    }, 300);
  });

  // 找当前打开的弹层（覆盖大半屏的 fixed 元素），供返回键先关弹层
  window.__findOpenModal__ = function() {
    var all = document.querySelectorAll('body *');
    var best = null;
    var bestArea = 0;
    var vw = window.innerWidth;
    var vh = window.innerHeight;
    for (var i = 0; i < all.length; i++) {
      var el = all[i];
      var st = getComputedStyle(el);
      if (st.position !== 'fixed' || st.visibility === 'hidden' || st.display === 'none' || st.opacity === '0') continue;
      var r = el.getBoundingClientRect();
      if (r.width < vw * 0.5 || r.height < vh * 0.5) continue;
      var area = r.width * r.height;
      if (area > bestArea) {
        bestArea = area;
        best = el;
      }
    }
    return best;
  };
  window.__closeTopModal__ = function() {
    var el = window.__findOpenModal__();
    if (el) {
      try { el.click(); } catch (e) {}
      return true;
    }
    return false;
  };
})();
  ''';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentUrl = widget.url;
    _currentTitle = widget.title;
    _readingStartTime = DateTime.now();
    _statsTimer = Timer.periodic(const Duration(seconds: 30), (_) => _flushReadingStats());
    _loadSettings();
    _initWebView();
  }

  Future<void> _loadSettings() async {
    final fontSize = await _storage.getSiteFontSize(_currentUrl);
    final lineHeight = await _storage.getSiteLineHeight(_currentUrl);
    final darkMode = await _storage.getDarkMode();
    final isDesktopSite = await _storage.isDesktopModeSite(_currentUrl);
    final savedZoom = await _storage.getSiteZoomLevel(_currentUrl);
    if (mounted) {
      setState(() {
        _fontSize = fontSize;
        _lineHeight = lineHeight;
        _darkMode = darkMode;
        _desktopMode = isDesktopSite;
        if (savedZoom != null) _zoomLevel = savedZoom;
      });
      if (savedZoom != null && savedZoom != 1.0) {
        Future.delayed(const Duration(milliseconds: 1500), _applyZoom);
      }
    }
  }

  Future<void> _initWebView() async {
    if (_kWebViewDebug) {
      await AndroidWebViewController.enableDebugging(true);
    }
    final bgColor = _darkMode ? const Color(0xFF1A1A2E) : Colors.white;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(bgColor)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) {
              setState(() {
                _progress = p / 100;
              });
            }
          },
          onPageStarted: (url) {
            if (mounted) {
              setState(() {
                _isLoading = true;
                _currentUrl = url;
              });
            }
            // 尽早注入知乎去左栏样式，避免先按侧栏占位布局再跳动
            _injectZhihuFix(url);
          },
          onPageFinished: (url) async {
            // 登录跳转完成后 Cookie 可能还在内存里，立即并延迟多次落盘
            _scheduleCookieFlush();
            await _injectJavaScript();
            // 最终兜底：部分站点在 onPageFinished 后异步渲染内容
            Future.delayed(const Duration(milliseconds: 2500), _injectStyles);
            // 获取页面标题
            try {
              final title = await _controller.getTitle();
              if (title != null && title.isNotEmpty) {
                _currentTitle = title;
              }
            } catch (_) {}
            _recordHistory();
            // 恢复阅读进度
            if (!_positionRestored) {
              Future.delayed(const Duration(milliseconds: 500), _restoreScrollPosition);
            }
            // 添加滚动监听保存进度
            _setupScrollListener();
            // 页面内导航后重读站点缩放：有记录则恢复，无记录沿用当前值
            await _loadZoomForNavigation(url);
            _setupZoomListener(_zoomLevel);
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
            }
          },
          onNavigationRequest: (request) {
            if (!_linkModeEnabled) {
              final uri = Uri.tryParse(request.url);
              if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
                return NavigationDecision.prevent;
              }
            }
            return NavigationDecision.navigate;
          },
          onUrlChange: (change) {
            if (change.url != null) {
              _currentUrl = change.url!;
              // 知乎 SPA 无刷新跳转不会走 onPageStarted，这里补触发重新扫描
              _injectZhihuFix(change.url!);
            }
          },
        ),
      )
      ..addJavaScriptChannel(
        'ReaderChannel',
        onMessageReceived: (msg) {
          _handleJavaScriptMessage(msg.message);
        },
      );
    // 先应用桌面 UA 再加载，避免与 loadRequest 竞态导致桌面模式偶发不生效
    try {
      final isDesktopSite = await _storage.isDesktopModeSite(widget.url);
      if (isDesktopSite) {
        _controller.setUserAgent(_desktopUserAgent);
      }
    } catch (_) {}
    _cookieFlushTimer?.cancel();
    _cookieFlushTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _flushWebCookies(),
    );
    await _controller.loadRequest(Uri.parse(widget.url));
  }

  Future<void> _flushWebCookies() async {
    try {
      await _cookieChannel.invokeMethod<bool>('flush');
    } catch (_) {
      // 测试环境或无原生通道时忽略
    }
  }

  void _scheduleCookieFlush() {
    _flushWebCookies();
    for (final delay in const [Duration(seconds: 2), Duration(seconds: 8)]) {
      Future.delayed(delay, _flushWebCookies);
    }
  }

  Future<void> _recordHistory() async {
    try {
      final item = HistoryItem(
        id: 'h_${DateTime.now().millisecondsSinceEpoch}_${_currentUrl.hashCode}',
        title: _currentTitle.isNotEmpty ? _currentTitle : _extractDomain(_currentUrl),
        url: _currentUrl,
        visitedAt: DateTime.now(),
      );
      await _storage.addHistory(item);
    } catch (_) {}
  }

  String _extractDomain(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.host;
    } catch (_) {
      return url;
    }
  }

  Future<void> _injectJavaScript() async {
    try {
      await _controller.runJavaScript(_jsInjection);
      await _controller.runJavaScript('window.__jumpEnabled__ = $_linkModeEnabled; window.__selectEnabled__ = $_selectEnabled;');
      await _injectZhihuFix();
      await _injectStyles();
    } catch (e) {
      // ignore
    }
  }

  Future<void> _injectZhihuFix([String? url]) async {
    final targetUrl = url ?? _currentUrl;
    if (!isZhihuWebUrl(targetUrl)) return;
    try {
      await _controller.runJavaScript(kZhihuLayoutFixScript);
    } catch (e) {
      // ignore
    }
  }

  Future<void> _injectStyles() async {
    try {
      final fontSizePx = _fontSize.toStringAsFixed(1);
      final h1Px = (_fontSize * 1.6).toStringAsFixed(1);
      final h2Px = (_fontSize * 1.4).toStringAsFixed(1);
      final h3Px = (_fontSize * 1.25).toStringAsFixed(1);
      final lineHeightStr = _lineHeight.toStringAsFixed(2);
      
      // Dark mode CSS injection
      final darkCss = _darkMode
          ? 'html,body{background-color:#1a1a2e!important;color:#e0e0e0!important;min-height:100%}*{color:#e0e0e0!important}a,a *{color:#64b5f6!important}h1,h2,h3,h4,h5,h6,h1 *,h2 *,h3 *{color:#fff!important}img{opacity:0.9}input,textarea,select{background-color:#2a2a3e!important;color:#e0e0e0!important;border-color:#444!important}'
          : '';
      final darkBg = _darkMode ? '#1a1a2e' : '';
      
      final darkJs = '(function(){'
          'var id="reader-dark-style";'
          'var old=document.getElementById(id);'
          'if(old)old.remove();'
          'var s=document.createElement("style");'
          's.id=id;'
          's.textContent="$darkCss";'
          '(document.head||document.documentElement).appendChild(s);'
          'document.documentElement.style.backgroundColor="$darkBg";'
          'document.body.style.backgroundColor="$darkBg";'
          '})()';
      await _controller.runJavaScript(darkJs);
      
      // Font style CSS
      final js = '''
(function() {
  var styleId = 'reader-font-style';
  var existing = document.getElementById(styleId);
  if (existing) existing.remove();
  var style = document.createElement('style');
  style.id = styleId;
  style.textContent = '* { font-size: ' + $fontSizePx + 'px !important; line-height: ' + $lineHeightStr + ' !important; } ' +
    'h1, h1 *, h1 > * { font-size: ' + $h1Px + 'px !important; } ' +
    'h2, h2 *, h2 > * { font-size: ' + $h2Px + 'px !important; } ' +
    'h3, h3 *, h3 > * { font-size: ' + $h3Px + 'px !important; } ';
  (document.head || document.documentElement).appendChild(style);

  var textElements = document.querySelectorAll('p, div, span, li, td, th, article, section, a, strong, em, b, i, blockquote, pre, code, small, label, button, input, textarea, option');
  for (var i = 0; i < textElements.length; i++) {
    var el = textElements[i];
    try {
      el.style.setProperty('font-size', ' ' + $fontSizePx + 'px', 'important');
      el.style.setProperty('line-height', ' ' + $lineHeightStr, 'important');
    } catch (e) {}
  }

  if (window.__readerFontObserver__) {
    try { window.__readerFontObserver__.disconnect(); } catch (e) {}
  }
  var obs = new MutationObserver(function(mutations) {
    mutations.forEach(function(m) {
      if (m.addedNodes) {
        for (var j = 0; j < m.addedNodes.length; j++) {
          var node = m.addedNodes[j];
          if (node.nodeType === 1) {
            try {
              node.style.setProperty('font-size', ' ' + $fontSizePx + 'px', 'important');
              node.style.setProperty('line-height', ' ' + $lineHeightStr, 'important');
            } catch (e) {}
          }
        }
      }
    });
  });
  obs.observe(document.body || document.documentElement, { childList: true, subtree: true });
  window.__readerFontObserver__ = obs;
})();
      ''';
      await _controller.runJavaScript(js);
    } catch (e) {
      // ignore
    }
  }

  Future<void> _updateLinkMode(bool enabled) async {
    try {
      await _controller.runJavaScript('window.__jumpEnabled__ = $enabled; window.__selectEnabled__ = $_selectEnabled;');
    } catch (e) {
      // ignore
    }
  }

  Future<void> _updateSelectMode(bool enabled) async {
    try {
      await _controller.runJavaScript('window.__jumpEnabled__ = $_linkModeEnabled; window.__selectEnabled__ = $enabled;');
    } catch (e) {
      // ignore
    }
  }

  Future<void> _clearHighlight() async {
    try {
      await _controller.runJavaScript('''
        (function() {
          if (window.__readerRemoveHighlight) {
            window.__readerRemoveHighlight();
          }
        })();
      ''');
    } catch (e) {
      // ignore
    }
  }

  Future<void> _loadZoomForNavigation(String url) async {
    try {
      final savedZoom = await _storage.getSiteZoomLevel(url);
      if (savedZoom == null) return;
      if (savedZoom != _zoomLevel) {
        _zoomLevel = savedZoom;
        if (mounted) setState(() {});
        await _applyZoom();
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _applyZoom() async {
    try {
      final zoomStr = _zoomLevel.toStringAsFixed(2);
      await _controller.runJavaScript('''
        (function() {
          var z = parseFloat('$zoomStr');
          document.documentElement.style.zoom = '$zoomStr';
          document.documentElement.setAttribute('data-zoom', $zoomStr);
          if (typeof window.__applyFixedZoom__ === 'function') {
            window.__applyFixedZoom__(z);
          }
        })();
      ''');
    } catch (e) {
      // ignore
    }
  }

  Future<void> _setupZoomListener([double? initialZoom]) async {
    final initZoomStr = (initialZoom ?? _zoomLevel).toStringAsFixed(2);
    try {
      await _controller.runJavaScript('''
        (function() {
          if (window.__zoomListenerAdded__) return;
          window.__zoomListenerAdded__ = true;
          var initDist = 0;
          var initZoom = parseFloat('$initZoomStr') || 1.0;
          var baseZoom = initZoom;
          function dist(t) {
            var dx = t[0].clientX - t[1].clientX;
            var dy = t[0].clientY - t[1].clientY;
            return Math.sqrt(dx*dx + dy*dy);
          }
          var DEBUG = $_kZoomDebugLogs;
          function debugLog(el, phase, extra) {
            if (!DEBUG) return;
            try {
              var r = el.getBoundingClientRect();
              ReaderChannel.postMessage(JSON.stringify({
                type: 'zoomDebug', phase: phase, extra: '' + extra,
                cls: ('' + el.className).slice(0, 80), id: el.id || '',
                w: Math.round(r.width), h: Math.round(r.height),
                l: Math.round(r.left), t: Math.round(r.top),
                vw: window.innerWidth, vh: window.innerHeight
              }));
            } catch (e) {}
          }
          function zNow() {
            return parseFloat(document.documentElement.getAttribute('data-zoom')) || 1;
          }
          function curK() {
            var z = zNow();
            return (z === 1) ? '' : (1 / z);
          }
          // 占满“布局视口”的浮层（背板/全屏容器）：宽度须落在视口附近，高度≥视口高。
          // 宽度必须有上限——只判下限会把“放大后比视口还宽”的定宽弹窗误当成背板，
          // 于是不补偿、按主缩放渲染，字体特大且右侧被裁（1.10.1 及之前的病根）。
          // 返回 null 表示元素当前不可见，先不判（等 600ms 复检）。
          function isViewportFilling(el) {
            var st;
            try { st = getComputedStyle(el); } catch (e) { return null; }
            if (!st || st.display === 'none' || st.visibility === 'hidden') return null;
            var r = el.getBoundingClientRect();
            if (r.width <= 0 || r.height <= 0) return null;
            var vw = window.innerWidth, vh = window.innerHeight;
            return r.width >= vw * 0.97 && r.width <= vw * 1.03 && r.height >= vh * 0.97;
          }
          // 全屏浮层不做 1/z 补偿，改为锚定到“真正可见的客户区”：
          // WebView 里布局视口（innerWidth）远大于可见客户区，全屏层按布局视口铺开，
          // 内部居中弹窗会偏出屏幕右缘（显示不全）；而补偿 1/z 又会把整层内容放大
          // 1/z 倍，溢出后被容器裁掉（字体特大）。锚定后该层盒=可见客户区，内容按
          // 主缩放重排进屏幕：字号与正文一致，且完整可见可滚动。
          var ANCHOR_PROPS = ['left', 'top', 'right', 'bottom', 'margin', 'width', 'height'];
          function anchorToVisible(el) {
            var cw = document.documentElement.clientWidth;
            var ch = document.documentElement.clientHeight;
            if (cw <= 0 || ch <= 0) return;
            if (!el.__zoomAnchorSaved__) {
              var saved = {};
              for (var i = 0; i < ANCHOR_PROPS.length; i++) {
                var p = ANCHOR_PROPS[i];
                saved[p] = [el.style.getPropertyValue(p), el.style.getPropertyPriority(p)];
              }
              el.__zoomAnchorSaved__ = saved;
            }
            // 盒尺寸要用 CSS px 写（渲染值 = CSS px × z），故除以当前缩放
            var k = zNow();
            el.style.setProperty('left', '0', 'important');
            el.style.setProperty('top', '0', 'important');
            el.style.setProperty('right', 'auto', 'important');
            el.style.setProperty('bottom', 'auto', 'important');
            el.style.setProperty('margin', '0', 'important');
            el.style.setProperty('width', (cw / k) + 'px', 'important');
            el.style.setProperty('height', (ch / k) + 'px', 'important');
            el.__zoomAnchored__ = true;
          }
          function setComp(el) {
            if (!el.__zoomSelf__) { el.__zoomOrig__ = el.style.zoom || ''; el.__zoomSelf__ = true; }
            el.style.zoom = curK();
          }
          function clearComp(el) {
            if (!el.__zoomSelf__) return;
            el.style.zoom = el.__zoomOrig__ || '';
            el.__zoomSelf__ = false;
          }
          function applyEl(el) {
            if (el.__zoomAnchored__) {
              var st;
              try { st = getComputedStyle(el); } catch (e) { return; }
              if (!st || st.display === 'none' || st.visibility === 'hidden' || st.position !== 'fixed') return;
              anchorToVisible(el);
              return;
            }
            setComp(el);
          }
          var list = window.__fixedZoomEls__ || (window.__fixedZoomEls__ = []);
          // 每个元素判两次（插入时 + 600ms 稳定复检，覆盖入场动画/异步内容），之后冻结结论
          function decide(el, finalPass) {
            if (el.__zoomAnchored__) { anchorToVisible(el); return; }
            if (el.__zoomDecided__ && !finalPass) { applyEl(el); return; }
            var full = isViewportFilling(el);
            if (full === null) { return; }
            if (finalPass) el.__zoomDecided__ = true;
            if (full) {
              clearComp(el);
              anchorToVisible(el);
            } else {
              setComp(el);
            }
            debugLog(el, finalPass ? 'settle' : 'track', full ? 'anchor' : 'comp');
          }
          function trackIfFixed(el) {
            var st;
            try { st = getComputedStyle(el); } catch (e) { return; }
            if (!st || st.position !== 'fixed') return;
            if (list.indexOf(el) >= 0) { applyEl(el); return; }
            list.push(el);
            decide(el, false);
            setTimeout(function() {
              if (!el.isConnected) return;
              decide(el, true);
            }, 600);
          }
          var MAX_SCAN = 400;
          function scanForFixed(rootEl) {
            if (!rootEl || rootEl.__zoomScanned__) return;
            rootEl.__zoomScanned__ = true;
            var count = 0;
            var stack = [rootEl];
            while (stack.length && count < MAX_SCAN) {
              var e2 = stack.pop();
              if (e2.nodeType !== 1) continue;
              count++;
              trackIfFixed(e2);
              var kids = e2.children;
              for (var i2 = 0; i2 < kids.length; i2++) stack.push(kids[i2]);
            }
          }
          function applyFixedZoom(z) {
            if (!window.__fixedSwept__) {
              window.__fixedSwept__ = true;
              scanForFixed(document.body);
            }
            for (var li = 0; li < list.length; li++) {
              var el = list[li];
              if (el.isConnected) applyEl(el);
            }
          }
          window.__applyFixedZoom__ = applyFixedZoom;
          function applyZoom(z) {
            z = Math.max(0.3, Math.min(5.0, z));
            document.documentElement.style.zoom = z;
            document.documentElement.setAttribute('data-zoom', z);
            applyFixedZoom(z);
          }
          if (!window.__shieldObserver__) {
            window.__shieldObserver__ = new MutationObserver(function(muts) {
              for (var mi = 0; mi < muts.length; mi++) {
                var nodes = muts[mi].addedNodes;
                for (var ni = 0; ni < nodes.length; ni++) {
                  var n = nodes[ni];
                  if (n.nodeType !== 1) continue;
                  scanForFixed(n);
                }
              }
            });
            // subtree:true 覆盖挂进 portal 容器的弹窗——旧版只看 body 直接子节点，
            // portal 弹窗漏补偿、按主缩放渲染过大超出右缘
            window.__shieldObserver__.observe(document.body, {childList: true, subtree: true});
          }
          // 旋转/可见视口尺寸变化后，锚定尺寸要跟着重算
          window.addEventListener('resize', function() {
            setTimeout(function() { applyFixedZoom(zNow()); }, 300);
          });
          document.addEventListener('touchstart', function(e) {
            if (e.touches.length === 2) {
              initDist = dist(e.touches);
              baseZoom = parseFloat(document.documentElement.getAttribute('data-zoom')) || 1.0;
            }
          }, {passive: true});
          document.addEventListener('touchmove', function(e) {
            if (e.touches.length === 2 && initDist > 0) {
              e.preventDefault();
              var curDist = dist(e.touches);
              var scale = curDist / initDist;
              applyZoom(baseZoom * scale);
            }
          }, {passive: false});
          document.addEventListener('touchend', function(e) {
            if (e.touches.length < 2 && initDist > 0) {
              var z = parseFloat(document.documentElement.getAttribute('data-zoom')) || 1.0;
              initDist = 0;
              ReaderChannel.postMessage(JSON.stringify({type: 'zoom', scale: z}));
            }
          }, {passive: true});
          applyZoom(initZoom);
        })();
      ''');
    } catch (e) {
      // ignore
    }
  }

  Future<void> _saveScrollPosition() async {
    try {
      final result = await _controller.runJavaScriptReturningResult('window.scrollY || window.pageYOffset || 0');
      final position = double.tryParse(result.toString()) ?? 0;
      if (position > 0) {
        await _storage.saveReadingProgress(_currentUrl, position);
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _restoreScrollPosition() async {
    try {
      final savedPosition = await _storage.getReadingPosition(_currentUrl);
      if (savedPosition != null && savedPosition > 0) {
        await _controller.runJavaScript('window.scrollTo(0, $savedPosition)');
        _positionRestored = true;
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _setupScrollListener() async {
    try {
      await _controller.runJavaScript('''
        (function() {
          if (window.__scrollListenerAdded__) return;
          window.__scrollListenerAdded__ = true;
          var scrollTimer = null;
          window.addEventListener('scroll', function() {
            if (scrollTimer) clearTimeout(scrollTimer);
            scrollTimer = setTimeout(function() {
              var position = window.scrollY || window.pageYOffset || 0;
              if (position > 0) {
                ReaderChannel.postMessage(JSON.stringify({type: 'scroll', position: position}));
              }
            }, 1000);
          });
        })();
      ''');
    } catch (e) {
      // ignore
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _flushWebCookies();
      _flushReadingStats();
      _saveScrollPosition();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cookieFlushTimer?.cancel();
    _statsTimer?.cancel();
    _flushWebCookies();
    _flushReadingStats();
    _saveScrollPosition();
    super.dispose();
  }

  Future<void> _flushReadingStats() async {
    if (_readingStartTime == null) return;
    final elapsed = DateTime.now().difference(_readingStartTime!);
    if (elapsed.inSeconds < 10) return;
    final seconds = elapsed.inSeconds;
    _readingStartTime = DateTime.now();
    await _storage.recordReadingSession(seconds, 0);
    if (!_articleCounted) {
      _articleCounted = true;
      await _storage.incrementArticleCount();
    }
  }

  void _toggleDesktopMode() {
    setState(() { _desktopMode = !_desktopMode; });
    _controller.setUserAgent(
      _desktopMode ? _desktopUserAgent : null,
    );
    _saveDesktopModePreference();
    _controller.reload();
  }

  Future<void> _saveDesktopModePreference() async {
    final domain = _extractDomain(_currentUrl);
    if (_desktopMode) {
      await _storage.addDesktopModeSite(domain);
    } else {
      await _storage.removeDesktopModeSite(domain);
    }
  }

  Future<void> _translatePage() async {
    if (_isTranslating) return;
    
    setState(() {
      _isTranslating = true;
      _showTranslation = !_showTranslation;
    });

    if (!_showTranslation) {
      try {
        await _controller.runJavaScript('''
          (function() {
            document.querySelectorAll('.reader-translation').forEach(function(el) { el.remove(); });
          })();
        ''');
      } catch (e) {
        // ignore
      }
      setState(() { _isTranslating = false; });
      return;
    }

    try {
      final engine = await _storage.getTranslationEngine();
      final supplier = await _storage.getActiveSupplier();
      _translationService.setEngine(engine);
      _translationService.setSupplier(supplier);

      // 收集段落并发送到Dart
      final completer = Completer<List<dynamic>>();
      _translateCompleter = completer;
      
      await _controller.runJavaScript('''
        (function() {
          var paragraphs = [];
          var elements = document.querySelectorAll('p, h1, h2, h3, h4, h5, h6, li');
          for (var i = 0; i < elements.length && paragraphs.length < 30; i++) {
            var el = elements[i];
            var text = (el.innerText || el.textContent || '').trim();
            if (text.length > 10 && text.length < 300 && /[a-zA-Z]/.test(text)) {
              paragraphs.push({index: i, text: text});
            }
          }
          ReaderChannel.postMessage(JSON.stringify({type: 'translate_batch', data: paragraphs}));
        })();
      ''');
      
      final paragraphs = await completer.future.timeout(const Duration(seconds: 5), onTimeout: () => <dynamic>[]);
      _translateCompleter = null;
      
      if (paragraphs.isEmpty) {
        setState(() { _isTranslating = false; });
        return;
      }

      // 逐段翻译并插入
      for (var i = 0; i < paragraphs.length; i++) {
        if (!mounted || !_showTranslation) break;
        
        final p = paragraphs[i] as Map<String, dynamic>;
        final text = p['text'] as String;
        final index = p['index'] as int;
        
        final result = await _translationService.translate(text);
        if (result.isError || result.translatedText.isEmpty) continue;
        
        final safeText = result.translatedText
            .replaceAll('\\', '\\\\')
            .replaceAll('`', '\\`')
            .replaceAll('\$', '\\\$')
            .replaceAll('\n', ' ')
            .replaceAll('\r', '');
        
        await _controller.runJavaScript('''
          (function() {
            var els = document.querySelectorAll('p, h1, h2, h3, h4, h5, h6, li');
            var el = els[$index];
            if (!el) return;
            if (el.nextElementSibling && el.nextElementSibling.classList.contains('reader-translation')) return;
            var div = document.createElement('div');
            div.className = 'reader-translation';
            div.style.cssText = 'color:#888!important;font-size:0.9em!important;padding:8px 12px!important;margin:4px 0 12px 0!important;border-left:3px solid #3457D5!important;background:rgba(52,87,213,0.05)!important;border-radius:0 4px 4px 0!important;';
            div.textContent = `$safeText`;
            el.parentNode.insertBefore(div, el.nextSibling);
          })();
        ''');
        
        if (mounted) setState(() { _progress = (i + 1) / paragraphs.length; });
        await Future.delayed(const Duration(milliseconds: 200));
      }
    } catch (e) {
      // ignore
    }
    
    if (mounted) setState(() { _isTranslating = false; _progress = 0; });
  }

  Widget _buildToggleButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: enabled
              ? activeColor.withValues(alpha: 0.15)
              : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: enabled ? activeColor : Colors.grey.shade300,
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: enabled ? activeColor : Colors.grey,
              size: 18,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: enabled ? activeColor : Colors.grey,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFontSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '阅读设置',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const SizedBox(width: 80, child: Text('字号', style: TextStyle(color: Color(0xFF3A3A4A)))),
                    Expanded(
                      child: Slider(
                        value: _fontSize,
                        min: 14,
                        max: 50,
                        divisions: 16,
                        activeColor: const Color(0xFF3457D5),
                        onChanged: (v) {
                          setSheetState(() => _fontSize = v);
                          setState(() {});
                          _storage.saveSiteFontSize(_currentUrl, v);
                          _injectStyles();
                        },
                      ),
                    ),
                    SizedBox(width: 40, child: Text('${_fontSize.round()}', textAlign: TextAlign.right)),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 80, child: Text('行距', style: TextStyle(color: Color(0xFF3A3A4A)))),
                    Expanded(
                      child: Slider(
                        value: _lineHeight,
                        min: 1.2,
                        max: 2.6,
                        divisions: 14,
                        activeColor: const Color(0xFF3457D5),
                        onChanged: (v) {
                          setSheetState(() => _lineHeight = v);
                          setState(() {});
                          _storage.saveSiteLineHeight(_currentUrl, v);
                          _injectStyles();
                        },
                      ),
                    ),
                    SizedBox(width: 40, child: Text(_lineHeight.toStringAsFixed(1), textAlign: TextAlign.right)),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _handleJavaScriptMessage(String message) {
    try {
      final Map<String, dynamic> data = jsonDecode(message) as Map<String, dynamic>;
      final type = data['type'] as String;

      if (type == 'word') {
        final text = data['text'] as String;
        showDialog(
          context: context,
          builder: (ctx) => DictionaryDialog(word: text),
        ).then((_) => _clearHighlight());
      } else if (type == 'sentence') {
        final text = data['text'] as String;
        final contextText = data['context'] as String?;
        showDialog(
          context: context,
          builder: (ctx) => TranslationDialog(text: text, contextText: contextText),
        ).then((_) => _clearHighlight());
      } else if (type == 'scroll') {
        final position = (data['position'] as num).toDouble();
        _storage.saveReadingProgress(_currentUrl, position);
      } else if (type == 'zoom') {
        final scale = (data['scale'] as num).toDouble();
        if (mounted) {
          setState(() { _zoomLevel = scale; });
          _storage.saveSiteZoomLevel(_currentUrl, scale);
        }
      } else if (type == 'translate_batch') {
        final batchData = data['data'] as List?;
        if (batchData != null && _translateCompleter != null && !_translateCompleter!.isCompleted) {
          _translateCompleter!.complete(batchData);
        }
      } else if (type == 'zoomDebug') {
        if (_kZoomDebugLogs) {
          debugPrint('zoomDebug[${data['phase']}] ${data['extra']} '
              '${data['cls']}#${data['id']} '
              'rect=${data['w']}x${data['h']}@(${data['l']},${data['t']}) '
              'vp=${data['vw']}x${data['vh']}');
        }
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _onBackPressed() async {
    try {
      // 页面有打开的弹层（图片查看器等）时，返回键先关闭弹层
      final hasModal = await _controller
          .runJavaScriptReturningResult('window.__findOpenModal__ ? !!window.__findOpenModal__() : false');
      if (hasModal == 'true') {
        await _controller.runJavaScript('window.__closeTopModal__ && window.__closeTopModal__();');
        await Future.delayed(const Duration(milliseconds: 300));
        final stillOpen = await _controller
            .runJavaScriptReturningResult('window.__findOpenModal__ ? !!window.__findOpenModal__() : false');
        if (stillOpen == 'false') return;
      }
    } catch (_) {}
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else {
      if (mounted) Navigator.of(context).pop();
    }
  }

  bool _edgeBackActive = false;
  double? _edgeBackStartX;

  @override
  Widget build(BuildContext context) {
    final bgColor = _darkMode ? const Color(0xFF1A1A2E) : Colors.white;
    final textColor = _darkMode ? Colors.white : Colors.black87;
    
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _onBackPressed();
        }
      },
      child: Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        elevation: 1,
        scrolledUnderElevation: 1,
        leading: IconButton(
          icon: Icon(Icons.home_outlined, color: textColor),
          tooltip: '返回收藏页',
          onPressed: () {
            if (mounted) Navigator.of(context).pop('home');
          },
        ),
        title: Text(
          _currentTitle.isNotEmpty ? _currentTitle : widget.title,
          style: TextStyle(color: textColor, fontSize: 17),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(
              _showTranslation ? Icons.translate : Icons.translate_outlined,
              color: _showTranslation ? const Color(0xFF3457D5) : textColor,
            ),
            tooltip: '整页翻译',
            onPressed: _translatePage,
          ),
          IconButton(
            icon: Icon(
              _desktopMode ? Icons.devices : Icons.devices_other,
              color: _desktopMode ? const Color(0xFF3457D5) : textColor,
            ),
            tooltip: _desktopMode ? '移动版' : '桌面版',
            onPressed: _toggleDesktopMode,
          ),
          IconButton(
            icon: const Icon(Icons.format_size, color: Color(0xFF3457D5)),
            tooltip: '字号',
            onPressed: _showFontSettings,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _isLoading || _isTranslating
              ? LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  backgroundColor: Colors.transparent,
                  valueColor: AlwaysStoppedAnimation(
                    _isTranslating ? const Color(0xFFE88D2E) : const Color(0xFF3457D5),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ),
      body: Stack(
        children: [
          // 左侧边缘向右滑动 = 后退（先关弹层，再 WebView 历史，最后退出页面）
          Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (!_edgeBackActive && e.position.dx <= 40) {
                _edgeBackActive = true;
                _edgeBackStartX = e.position.dx;
              }
            },
            onPointerMove: (e) {
              if (_edgeBackActive &&
                  _edgeBackStartX != null &&
                  e.position.dx - _edgeBackStartX! > 60) {
                _edgeBackActive = false;
                _edgeBackStartX = null;
                _onBackPressed();
              }
            },
            onPointerUp: (e) {
              _edgeBackActive = false;
              _edgeBackStartX = null;
            },
            onPointerCancel: (e) {
              _edgeBackActive = false;
              _edgeBackStartX = null;
            },
            child: WebViewWidget(controller: _controller),
          ),
          // 底部开关按钮：跳转 + 选词
          Positioned(
            left: 12,
            bottom: 32,
            child: Row(
              children: [
                _buildToggleButton(
                  icon: Icons.open_in_new,
                  label: '跳转',
                  enabled: _linkModeEnabled,
                  activeColor: const Color(0xFF3457D5),
                  onTap: () {
                    setState(() { _linkModeEnabled = !_linkModeEnabled; });
                    _updateLinkMode(_linkModeEnabled);
                  },
                ),
                const SizedBox(width: 8),
                _buildToggleButton(
                  icon: Icons.text_fields,
                  label: '选词',
                  enabled: _selectEnabled,
                  activeColor: const Color(0xFFE88D2E),
                  onTap: () {
                    setState(() { _selectEnabled = !_selectEnabled; });
                    _updateSelectMode(_selectEnabled);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
