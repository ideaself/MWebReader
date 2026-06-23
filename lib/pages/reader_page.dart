import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'dart:async';
import 'dart:convert';
import '../models/history_item.dart';
import '../services/storage_service.dart';
import '../services/translation_service.dart';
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

class _ReaderPageState extends State<ReaderPage> {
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
  double _scrollPosition = 0;
  bool _positionRestored = false;
  bool _isTranslating = false;
  bool _showTranslation = false;
  Completer<List<dynamic>>? _translateCompleter;
  DateTime? _readingStartTime;
  int _readWords = 0;
  bool _isOfflineSaved = false;
  bool _desktopMode = false;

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
    while (start > 0 && !/[.!?\u3002\uff01\uff1f\n]/.test(text[start - 1])) start--;
    var end = pos;
    while (end < text.length && !/[.!?\u3002\uff01\uff1f\n]/.test(text[end])) end++;
    if (end < text.length) end++;
    var sentence = text.substring(start, end).trim();
    return sentence && sentence.length > 2 ? {sentence: sentence, node: textNode, start: start, end: end} : null;
  }

  function sendWord(text) {
    var now = Date.now();
    if (now < dialogCooldown) return;
    dialogCooldown = now + 800;
    ReaderChannel.postMessage(JSON.stringify({type: 'word', text: text}));
  }

  function sendSentence(text) {
    var now = Date.now();
    if (now < dialogCooldown) return;
    dialogCooldown = now + 800;
    ReaderChannel.postMessage(JSON.stringify({type: 'sentence', text: text}));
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
        sendSentence(cleaned);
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
      sendSentence(result.sentence);
    }
  });

  document.addEventListener('touchstart', function(e) {
    if (!window.__selectEnabled__) return;
    var touch = e.touches[0];
    longPressTriggered = false;
    longPressTimer = setTimeout(function() {
      longPressTriggered = true;
      var result = getSentenceAtPoint(touch.clientX, touch.clientY);
      if (result) {
        highlightText(result.node, result.start, result.end, 'rgba(52, 87, 213, 0.2)', '#E88D2E');
        sendSentence(result.sentence);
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
          sendSentence(cleaned);
        }
      }
    }, 300);
  });
})();
  ''';

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    _currentTitle = widget.title;
    _readingStartTime = DateTime.now();
    _loadSettings();
    _initWebView();
  }

  Future<void> _loadSettings() async {
    final fontSize = await _storage.getFontSize();
    final lineHeight = await _storage.getLineHeight();
    final darkMode = await _storage.getDarkMode();
    if (mounted) {
      setState(() {
        _fontSize = fontSize;
        _lineHeight = lineHeight;
        _darkMode = darkMode;
      });
      Future.delayed(const Duration(milliseconds: 300), _injectStyles);
      Future.delayed(const Duration(milliseconds: 1200), _injectStyles);
      Future.delayed(const Duration(milliseconds: 3000), _injectStyles);
    }
  }

  Future<void> _initWebView() async {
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
          },
          onPageFinished: (url) async {
            await _injectJavaScript();
            Future.delayed(const Duration(milliseconds: 300), _injectStyles);
            Future.delayed(const Duration(milliseconds: 1000), _injectStyles);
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
    
    // 检查是否有离线内容
    final offlineHtml = await _storage.getOfflineContent(widget.url);
    if (offlineHtml != null && mounted) {
      setState(() { _isOfflineSaved = true; });
      await _controller.loadHtmlString(offlineHtml);
    } else {
      await _controller.loadRequest(Uri.parse(widget.url));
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
      await _injectStyles();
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

  Future<void> _saveScrollPosition() async {
    try {
      final result = await _controller.runJavaScriptReturningResult('window.scrollY || window.pageYOffset || 0');
      final position = double.tryParse(result.toString()) ?? 0;
      if (position > 0) {
        _scrollPosition = position;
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
  void dispose() {
    _saveScrollPosition();
    _recordReadingTime();
    super.dispose();
  }

  Future<void> _recordReadingTime() async {
    if (_readingStartTime != null) {
      final duration = DateTime.now().difference(_readingStartTime!);
      if (duration.inSeconds > 5) {
        // 获取页面单词数
        try {
          final result = await _controller.runJavaScriptReturningResult(
            'document.body ? document.body.innerText.split(/\\s+/).filter(w => w.length > 0).length : 0'
          );
          _readWords = int.tryParse(result.toString()) ?? 0;
        } catch (e) {}
        
        await _storage.recordReadingSession(duration.inSeconds, _readWords);
        await _storage.incrementArticleCount();
      }
    }
  }

  Future<void> _saveOffline() async {
    if (_isOfflineSaved) return;
    
    try {
      final html = await _controller.runJavaScriptReturningResult('document.documentElement.outerHTML');
      if (html != null) {
        await _storage.saveOfflineContent(widget.url, html.toString());
        setState(() { _isOfflineSaved = true; });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已保存离线阅读'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('保存失败: $e'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _toggleDesktopMode() {
    setState(() { _desktopMode = !_desktopMode; });
    _controller.setUserAgent(
      _desktopMode
          ? 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
          : null,
    );
    _controller.reload();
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
      } catch (e) {}
      setState(() { _isTranslating = false; });
      return;
    }

    try {
      final engine = await _storage.getTranslationEngine();
      final apiKey = await _storage.getDeepSeekApiKey();
      _translationService.setEngine(engine);
      _translationService.setDeepSeekApiKey(apiKey);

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
            div.textContent = `${safeText}`;
            el.parentNode.insertBefore(div, el.nextSibling);
          })();
        ''');
        
        if (mounted) setState(() { _progress = (i + 1) / paragraphs.length; });
        await Future.delayed(const Duration(milliseconds: 200));
      }
    } catch (e) {}
    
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
                          _storage.saveFontSize(v);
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
                          _storage.saveLineHeight(v);
                          _injectStyles();
                        },
                      ),
                    ),
                    SizedBox(width: 40, child: Text('${_lineHeight.toStringAsFixed(1)}', textAlign: TextAlign.right)),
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
        showDialog(
          context: context,
          builder: (ctx) => TranslationDialog(text: text),
        ).then((_) => _clearHighlight());
      } else if (type == 'scroll') {
        final position = (data['position'] as num).toDouble();
        _scrollPosition = position;
        _storage.saveReadingProgress(_currentUrl, position);
      } else if (type == 'translate_batch') {
        final batchData = data['data'] as List?;
        if (batchData != null && _translateCompleter != null && !_translateCompleter!.isCompleted) {
          _translateCompleter!.complete(batchData);
        }
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _onBackPressed() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else {
      if (mounted) Navigator.of(context).pop();
    }
  }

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
          icon: Icon(Icons.arrow_back_ios, color: textColor),
          onPressed: _onBackPressed,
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
            icon: Icon(
              _isOfflineSaved ? Icons.cloud_done : Icons.cloud_upload_outlined,
              color: _isOfflineSaved ? const Color(0xFF2DB489) : textColor,
            ),
            tooltip: _isOfflineSaved ? '已离线' : '保存离线',
            onPressed: _isOfflineSaved ? null : _saveOffline,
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
          WebViewWidget(controller: _controller),
          // 底部两个开关按钮：跳转 + 选词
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
