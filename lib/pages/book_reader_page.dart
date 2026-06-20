import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/book.dart';
import '../services/epub_service.dart';
import '../services/mobi_service.dart';
import '../widgets/dictionary_dialog.dart';
import '../widgets/translation_dialog.dart';

/// 电子书阅读器
///
/// - EPUB：使用 WebView 渲染 HTML，支持图片和排版
/// - MOBI：解析后使用 WebView 渲染 HTML 化的内容
class BookReaderPage extends StatefulWidget {
  final Book book;

  const BookReaderPage({super.key, required this.book});

  @override
  State<BookReaderPage> createState() => _BookReaderPageState();
}

class _BookReaderPageState extends State<BookReaderPage> {
  // epub 数据
  EpubBookData? _epubBook;
  // mobi 数据
  MobiBookData? _mobiBook;

  bool _isLoading = true;
  int _currentChapter = 0;
  double _fontSize = 18.0;
  double _lineHeight = 1.8;

  final _epubService = EpubService();
  final _mobiService = MobiService();

  // WebViewController（仅 epub 用）
  WebViewController? _webController;

  // 是否使用 WebView 模式（epub 是，mobi 也是）
  bool get _useWebView => true;

  String? _fileFormat;

  @override
  void initState() {
    super.initState();
    _loadBook();
  }

  Future<void> _loadBook() async {
    setState(() => _isLoading = true);
    try {
      final lowerPath = widget.book.filePath.toLowerCase();
      if (lowerPath.endsWith('.epub')) {
        _fileFormat = 'epub';
        _epubBook = await _epubService.parseEpub(widget.book.filePath);
        if (widget.book.lastChapter != null &&
            widget.book.lastChapter! < (_epubBook?.chapters.length ?? 0)) {
          _currentChapter = widget.book.lastChapter!;
        }
      } else if (lowerPath.endsWith('.mobi') ||
          lowerPath.endsWith('.azw3') ||
          lowerPath.endsWith('.azw')) {
        _fileFormat = 'mobi';
        _mobiBook = await _mobiService.parseMobi(widget.book.filePath);
        if (widget.book.lastChapter != null &&
            widget.book.lastChapter! < (_mobiBook?.chapters.length ?? 0)) {
          _currentChapter = widget.book.lastChapter!;
        }
      } else {
        // 其他格式：尝试 epub，再尝试 mobi，最后降级为文本展示
        _fileFormat = 'epub';
        _epubBook = await _epubService.parseEpub(widget.book.filePath);
        if (_epubBook == null || _epubBook!.chapters.isEmpty) {
          _fileFormat = 'mobi';
          _mobiBook = await _mobiService.parseMobi(widget.book.filePath);
        }
      }

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('加载失败: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  int get _totalChapters {
    if (_fileFormat == 'epub') return _epubBook?.chapters.length ?? 0;
    if (_fileFormat == 'mobi') return _mobiBook?.chapters.length ?? 0;
    return 0;
  }

  String _currentChapterTitle() {
    if (_fileFormat == 'epub') {
      return _epubBook?.chapters[_currentChapter].title ?? 'Chapter ${_currentChapter + 1}';
    }
    if (_fileFormat == 'mobi') {
      return _mobiBook?.chapters[_currentChapter].title ?? 'Chapter ${_currentChapter + 1}';
    }
    return '';
  }

  void _goToChapter(int index) {
    if (index < 0 || index >= _totalChapters) return;
    setState(() => _currentChapter = index);
  }

  void _showChapterList() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    const Text(
                      '目录',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '共 $_totalChapters 章',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: EdgeInsets.zero,
                  itemCount: _totalChapters,
                  itemBuilder: (ctx, index) {
                    final isCurrent = index == _currentChapter;
                    String title;
                    if (_fileFormat == 'epub') {
                      title = _epubBook!.chapters[index].title;
                    } else {
                      title = _mobiBook!.chapters[index].title;
                    }
                    return ListTile(
                      leading: isCurrent
                          ? const Icon(Icons.play_arrow, color: Color(0xFF3457D5), size: 18)
                          : null,
                      title: Text(
                        title,
                        style: TextStyle(
                          color: isCurrent ? const Color(0xFF3457D5) : const Color(0xFF1A1A2E),
                          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
                          fontSize: 15,
                        ),
                      ),
                      subtitle: Text(
                        '第 ${index + 1} / $_totalChapters 章',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                      ),
                      selected: isCurrent,
                      selectedTileColor: const Color(0xFFF0F3FC),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _goToChapter(index);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 构建 HTML 内容（仅文本，用于字典翻译弹窗）
  String _getPlainTextForChapter() {
    if (_fileFormat == 'epub' && _epubBook != null) {
      return _epubService.extractTextFromHtml(_epubBook!.chapters[_currentChapter].content);
    }
    if (_fileFormat == 'mobi' && _mobiBook != null) {
      return _mobiBook!.chapters[_currentChapter].plainText;
    }
    return '';
  }

  // 构建 WebView 渲染的 HTML
  String _buildHtmlForChapter() {
    if (_fileFormat == 'epub' && _epubBook != null) {
      return _epubService.buildReadableHtml(
        _epubBook!.chapters[_currentChapter],
        _epubBook!.images,
        fontSize: _fontSize,
        lineHeight: _lineHeight,
      );
    }
    if (_fileFormat == 'mobi' && _mobiBook != null) {
      return _mobiService.buildHtmlFromMobi(
        _mobiBook!.chapters[_currentChapter],
        fontSize: _fontSize,
        lineHeight: _lineHeight,
      );
    }
    return '';
  }

  // 在章节 HTML 末尾注入处理点击/长按的 JS
  String _injectReaderJs(String html) {
    const script = r'''
<script>
(function() {
  // 禁用原生文本选择和菜单
  document.body.style.userSelect = 'none';
  document.body.style.webkitUserSelect = 'none';
  document.body.style.webkitTouchCallout = 'none';
  document.body.style.webkitUserDrag = 'none';

  var longPressTriggered = false;
  var pressTimer = null;
  var lastRange = null;      // 长按保存的 range（供高亮用）
  var highlightSpan = null;  // 当前高亮元素
  var startX = 0, startY = 0;

  function clearHighlight() {
    try {
      if (highlightSpan) {
        var parent = highlightSpan.parentNode;
        while (highlightSpan.firstChild) {
          parent.insertBefore(highlightSpan.firstChild, highlightSpan);
        }
        parent.removeChild(highlightSpan);
        highlightSpan = null;
      }
      var sel = window.getSelection();
      if (sel) sel.removeAllRanges();
    } catch (e) {}
  }

  function getRangeAtPoint(x, y) {
    try {
      if (document.caretRangeFromPoint) return document.caretRangeFromPoint(x, y);
      if (document.caretPositionFromPoint) {
        var cp = document.caretPositionFromPoint(x, y);
        if (!cp) return null;
        var r = document.createRange();
        r.setStart(cp.offsetNode, cp.offset);
        r.setEnd(cp.offsetNode, cp.offset);
        return r;
      }
    } catch (e) {}
    return null;
  }

  // 获取点击位置所在的文本节点
  function getTextNodeAtPoint(x, y) {
    var el = document.elementFromPoint(x, y);
    if (!el) return null;
    // 在元素内查找包含点的文本节点
    var range = getRangeAtPoint(x, y);
    if (range && range.startContainer && range.startContainer.nodeType === 3) {
      return range.startContainer;
    }
    return null;
  }

  // 查找一个祖先段落/容器元素（用于句子扩展范围）
  function getBlockContainer(node) {
    var cur = node;
    while (cur && cur.parentNode) {
      var n = cur.nodeName;
      if (n === 'P' || n === 'DIV' || n === 'LI' || n === 'BLOCKQUOTE' ||
          n === 'H1' || n === 'H2' || n === 'H3' || n === 'H4' || n === 'BODY') {
        return cur;
      }
      cur = cur.parentNode;
    }
    return null;
  }

  // 收集块级元素内的所有文本节点（用于句子查找）
  function collectTextNodes(container) {
    var nodes = [];
    if (!container) return nodes;
    var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT, {
      acceptNode: function(node) {
        var p = node.parentNode;
        while (p) {
          if (p.nodeType === 1 && getComputedStyle(p).display === 'none') return NodeFilter.FILTER_REJECT;
          p = p.parentNode;
        }
        return (node.nodeValue && node.nodeValue.trim().length > 0)
          ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    });
    var n = walker.nextNode();
    while (n) { nodes.push(n); n = walker.nextNode(); }
    return nodes;
  }

  // 判断是否是句子结束符
  function isSentenceEnd(ch) {
    if (!ch) return true;
    var code = ch.charCodeAt(0);
    // 英文：. ! ? ; 换行
    if (code === 46 || code === 33 || code === 63 || code === 59) return true; // . ! ? ;
    // 中文：。 ！ ？ ； 、 逗号也算分隔符
    if (code === 0x3002 || code === 0xFF01 || code === 0xFF1F || code === 0xFF1B || code === 0xFF0C) return true;
    // 换行符
    if (code === 10 || code === 13) return true;
    return false;
  }

  // 判断字符是否是单词字符（英文单词或中文）
  function isWordChar(ch) {
    if (!ch) return false;
    // A-Z a-z 扩展拉丁字符（带重音符号等）
    if (/[A-Za-z\u00C0-\u024F]/.test(ch)) return true;
    // CJK 统一汉字
    if (/[\u4e00-\u9fa5]/.test(ch)) return true;
    return false;
  }

  // 从一个点击位置扩展出整句文本
  function getSentenceAtPoint(x, y) {
    var range = getRangeAtPoint(x, y);
    if (!range) return null;
    var startNode = range.startContainer;
    if (!startNode || startNode.nodeType !== 3) return null;
    var startOffset = range.startOffset;
    var text = startNode.nodeValue;
    if (!text) return null;

    var container = getBlockContainer(startNode);
    if (!container) return null;

    // 收集块内所有文本节点，找到当前节点在其中的索引
    var textNodes = collectTextNodes(container);
    var curIdx = textNodes.indexOf(startNode);
    if (curIdx < 0) {
      // fallback：只用当前节点
      textNodes = [startNode];
      curIdx = 0;
    }

    // 向后扩展（从当前节点往后）
    var parts = [];
    var reachedEnd = false;

    // 当前节点前半（从 startIdx 向左到句首）
    var leftStart = startOffset;
    while (leftStart > 0 && !isSentenceEnd(text.charAt(leftStart - 1))) leftStart--;
    // 当前节点后半（从 startOffset 向右到句末）
    var rightEnd = startOffset;
    while (rightEnd < text.length && !isSentenceEnd(text.charAt(rightEnd))) rightEnd++;
    // 如果在句末字符，把它也包含
    if (rightEnd < text.length && isSentenceEnd(text.charAt(rightEnd))) {
      rightEnd++;
      reachedEnd = true;
    } else if (rightEnd === text.length) {
      reachedEnd = true;
    }

    // 当前节点的片段
    var currentPart = text.substring(leftStart, rightEnd);
    parts.push(currentPart);

    // 向后扩展更多节点（直到找到句子结束符）
    if (!reachedEnd) {
      for (var i = curIdx + 1; i < textNodes.length; i++) {
        var nxt = textNodes[i].nodeValue || '';
        var j = 0;
        while (j < nxt.length && !isSentenceEnd(nxt.charAt(j))) j++;
        if (j < nxt.length) {
          // 包含结束符
          parts.push(nxt.substring(0, j + 1));
          reachedEnd = true;
          break;
        } else {
          parts.push(nxt);
        }
      }
    }

    // 向前扩展前半部分（当前节点之前的文本节点，直到句子开头）
    var frontParts = [];
    var frontReached = (leftStart === 0 && text.charAt(0) && isSentenceEnd(text.charAt(0)));
    if (leftStart === 0) {
      for (var k = curIdx - 1; k >= 0; k--) {
        var prev = textNodes[k].nodeValue || '';
        var m = prev.length - 1;
        while (m >= 0 && !isSentenceEnd(prev.charAt(m))) m--;
        if (m >= 0) {
          // 包含这个句子结束符之后的内容
          frontParts.unshift(prev.substring(m + 1));
          frontReached = true;
          break;
        } else {
          frontParts.unshift(prev);
        }
      }
    }

    var sentence = (frontParts.join('') + parts.join('')).trim();
    // 清理多余空白
    sentence = sentence.replace(/\s+/g, ' ').trim();
    if (sentence.length < 3) return null;
    return sentence;
  }

  // 获取单词（用于查词）
  function getWordAtPoint(x, y) {
    var range = getRangeAtPoint(x, y);
    if (!range) return null;
    var node = range.startContainer;
    if (!node || node.nodeType !== 3) return null;
    var text = node.nodeValue;
    if (!text) return null;
    var offset = range.startOffset;
    var start = offset;
    var end = offset;
    while (start > 0 && isWordChar(text.charAt(start - 1))) start--;
    while (end < text.length && isWordChar(text.charAt(end))) end++;
    if (end - start < 1) return null;
    var word = text.substring(start, end).trim();
    return word.length > 0 ? word : null;
  }

  function sendToDart(type, value) {
    try {
      var msg = JSON.stringify({ type: type, value: value });
      if (typeof ReaderChannel !== 'undefined' && ReaderChannel.postMessage) {
        ReaderChannel.postMessage(msg);
      } else if (typeof window.ReaderChannel !== 'undefined') {
        window.ReaderChannel.postMessage(msg);
      }
    } catch (err) {}
  }

  // 创建可视化句子高亮：用 <span class="reader-sentence-hl"> 包裹
  function highlightSentenceAt(x, y) {
    clearHighlight();
    var range = getRangeAtPoint(x, y);
    if (!range) return null;
    var startNode = range.startContainer;
    if (!startNode || startNode.nodeType !== 3) return null;
    var startOffset = range.startOffset;
    var text = startNode.nodeValue;
    if (!text) return null;

    var container = getBlockContainer(startNode);
    if (!container) return null;

    var textNodes = collectTextNodes(container);
    var curIdx = textNodes.indexOf(startNode);
    if (curIdx < 0) return null;

    // 在 startNode 中找句子起点
    var ls = startOffset;
    while (ls > 0 && !isSentenceEnd(text.charAt(ls - 1))) ls--;
    var re = startOffset;
    while (re < text.length && !isSentenceEnd(text.charAt(re))) re++;
    var includeTrailing = false;
    if (re < text.length && isSentenceEnd(text.charAt(re))) {
      re++;
      includeTrailing = true;
    }

    // 收集要高亮的 range 片段
    var ranges = [];
    // 起点节点
    var r1 = document.createRange();
    r1.setStart(startNode, ls);
    if (includeTrailing || re < text.length) {
      r1.setEnd(startNode, re);
    } else {
      r1.setEnd(startNode, text.length);
    }
    ranges.push(r1);

    // 后续节点
    if (!includeTrailing) {
      for (var i = curIdx + 1; i < textNodes.length; i++) {
        var nxt = textNodes[i];
        var ntxt = nxt.nodeValue || '';
        var j = 0;
        while (j < ntxt.length && !isSentenceEnd(ntxt.charAt(j))) j++;
        var rr = document.createRange();
        rr.setStart(nxt, 0);
        if (j < ntxt.length) {
          rr.setEnd(nxt, j + 1);
          ranges.push(rr);
          break;
        } else {
          rr.setEnd(nxt, ntxt.length);
          ranges.push(rr);
        }
      }
    }

    // 用 span 包裹每个范围
    try {
      var wrapper = document.createElement('span');
      wrapper.className = 'reader-sentence-hl';
      wrapper.style.cssText =
        'background: rgba(52,87,213,0.22); border-radius: 3px; padding: 0 1px;';
      // 从后向前包装，避免索引错位
      for (var k = ranges.length - 1; k >= 0; k--) {
        var r = ranges[k];
        if (k === 0) {
          try {
            r.surroundContents(wrapper);
            highlightSpan = wrapper;
          } catch (e) {
            // fallback：无法 surround（跨节点时），用高亮 selection 代替
            var sel = window.getSelection();
            if (sel) {
              sel.removeAllRanges();
              for (var p = 0; p < ranges.length; p++) {
                try { sel.addRange(ranges[p]); } catch (err) {}
              }
              setTimeout(function() { clearHighlight(); }, 1500);
            }
          }
        }
      }
      // 1.5 秒后自动清除高亮
      setTimeout(function() { clearHighlight(); }, 1500);
    } catch (e) {
      // 高亮失败，继续发送消息
    }

    // 组装句子文本
    var result = '';
    for (var q = 0; q < ranges.length; q++) {
      try { result += ranges[q].toString(); } catch (e) {}
    }
    return result.trim().replace(/\s+/g, ' ');
  }

  // ===== 事件处理 =====

  document.addEventListener('touchstart', function(e) {
    if (e.touches.length !== 1) return;
    var t = e.touches[0];
    startX = t.clientX;
    startY = t.clientY;
    longPressTriggered = false;
    lastRange = getRangeAtPoint(t.clientX, t.clientY);

    if (pressTimer) clearTimeout(pressTimer);
    pressTimer = setTimeout(function() {
      // 长按：先高亮并获取整句文本
      var sentenceTxt = highlightSentenceAt(startX, startY);
      if (!sentenceTxt) {
        sentenceTxt = getSentenceAtPoint(startX, startY);
      }
      if (!sentenceTxt || sentenceTxt.length < 2) {
        // 如果句子没找到，退回长按单词
        var w = getWordAtPoint(startX, startY);
        if (w) {
          longPressTriggered = true;
          sendToDart('longpress', w);
        }
        pressTimer = null;
        return;
      }
      longPressTriggered = true;
      pressTimer = null;
      sendToDart('longpress', sentenceTxt);
    }, 500);
  }, { passive: true });

  document.addEventListener('touchmove', function(e) {
    if (pressTimer) {
      // 轻微移动不取消；大移动才取消
      if (e.touches && e.touches.length === 1) {
        var dx = Math.abs(e.touches[0].clientX - startX);
        var dy = Math.abs(e.touches[0].clientY - startY);
        if (dx > 12 || dy > 12) {
          clearTimeout(pressTimer);
          pressTimer = null;
        }
      } else {
        clearTimeout(pressTimer);
        pressTimer = null;
      }
    }
  }, { passive: true });

  document.addEventListener('touchend', function(e) {
    if (pressTimer) { clearTimeout(pressTimer); pressTimer = null; }
    if (longPressTriggered) {
      // 长按已触发，阻止后续 click 事件
      e.preventDefault();
      e.stopPropagation();
      setTimeout(function() { longPressTriggered = false; }, 400);
    }
  });

  document.addEventListener('touchcancel', function() {
    if (pressTimer) { clearTimeout(pressTimer); pressTimer = null; }
  });

  // 点击查词
  document.addEventListener('click', function(e) {
    if (longPressTriggered) return;
    clearHighlight();
    var word = getWordAtPoint(e.clientX, e.clientY);
    if (!word || word.length < 1) return;
    // 短暂高亮
    var range = getRangeAtPoint(e.clientX, e.clientY);
    if (range) {
      var node = range.startContainer;
      if (node && node.nodeType === 3) {
        var txt = node.nodeValue || '';
        var idx = txt.indexOf(word);
        if (idx >= 0) {
          try {
            var r2 = document.createRange();
            r2.setStart(node, idx);
            r2.setEnd(node, idx + word.length);
            var wrap = document.createElement('span');
            wrap.style.cssText = 'background: rgba(52,87,213,0.25); border-radius: 3px;';
            r2.surroundContents(wrap);
            var savedWrap = wrap;
            setTimeout(function() {
              try {
                var p = savedWrap.parentNode;
                if (p) {
                  while (savedWrap.firstChild) p.insertBefore(savedWrap.firstChild, savedWrap);
                  p.removeChild(savedWrap);
                }
              } catch (e) {}
            }, 700);
          } catch (e) {}
        }
      }
    }
    sendToDart('tap', word);
  });

  // 桌面鼠标支持
  var mouseTimer = null;
  var mouseX = 0, mouseY = 0;
  document.addEventListener('mousedown', function(e) {
    if (e.button !== 0) return;
    mouseX = e.clientX;
    mouseY = e.clientY;
    longPressTriggered = false;
    if (mouseTimer) clearTimeout(mouseTimer);
    mouseTimer = setTimeout(function() {
      var sentenceTxt = highlightSentenceAt(mouseX, mouseY);
      if (!sentenceTxt) sentenceTxt = getSentenceAtPoint(mouseX, mouseY);
      if (!sentenceTxt) {
        var w = getWordAtPoint(mouseX, mouseY);
        if (w) { longPressTriggered = true; sendToDart('longpress', w); }
        mouseTimer = null;
        return;
      }
      longPressTriggered = true;
      mouseTimer = null;
      sendToDart('longpress', sentenceTxt);
    }, 500);
  });
  document.addEventListener('mouseup', function() {
    if (mouseTimer) { clearTimeout(mouseTimer); mouseTimer = null; }
  });
  document.addEventListener('mousemove', function(e) {
    if (mouseTimer) {
      var dx = Math.abs(e.clientX - mouseX);
      var dy = Math.abs(e.clientY - mouseY);
      if (dx > 8 || dy > 8) { clearTimeout(mouseTimer); mouseTimer = null; }
    }
  });
})();
</script>''';
    return html.replaceFirst('</body>', script + '</body>');
  }

  // 初始化/更新 WebView
  void _ensureWebView() {
    final chapterHtml = _injectReaderJs(_buildHtmlForChapter());
    final htmlDataUri = Uri.dataFromString(
      chapterHtml,
      mimeType: 'text/html',
      encoding: Encoding.getByName('utf-8'),
    ).toString();

    if (_webController == null) {
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..addJavaScriptChannel(
          'ReaderChannel',
          onMessageReceived: (JavaScriptMessage message) {
            try {
              final data = jsonDecode(message.message) as Map<String, dynamic>;
              final type = data['type'] as String?;
              final value = data['value'] as String?;
              if (value == null || value.isEmpty) return;
              if (type == 'tap') {
                _showDictionary(value);
              } else if (type == 'longpress') {
                _showTranslation(value);
              }
            } catch (_) {
              // json 解析失败就忽略
            }
          },
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {},
          ),
        )
        ..loadRequest(Uri.parse(htmlDataUri));
    } else {
      _webController!.loadRequest(Uri.parse(htmlDataUri));
    }
  }

  void _showDictionary(String word) {
    // 支持中英文：英文保留字母连字符，中文保留汉字
    final cleanWord = word.replaceAll(RegExp(r"[^A-Za-z'\u4e00-\u9fa5]"), '').trim();
    if (cleanWord.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => DictionaryDialog(word: cleanWord),
    );
  }

  void _showTranslation(String text) {
    final cleanText = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleanText.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => TranslationDialog(text: cleanText),
    );
  }

  void _showReadingActions() {
    // 显示查询框：用户可以粘贴内容进行查询
    final textController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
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
              const SizedBox(height: 12),
              const Text(
                '手动查询',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E)),
              ),
              const SizedBox(height: 4),
              Text(
                '输入一个单词查字典，或输入一段文字翻译。',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                maxLines: 4,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: '在此输入内容……',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF7F8FB),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final text = textController.text.trim();
                        if (text.isNotEmpty) {
                          Navigator.of(ctx).pop();
                          _showDictionary(text);
                        }
                      },
                      icon: const Icon(Icons.menu_book, color: Color(0xFF3457D5)),
                      label: const Text(
                        '查词',
                        style: TextStyle(color: Color(0xFF3457D5), fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF3457D5)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final text = textController.text.trim();
                        if (text.isNotEmpty) {
                          Navigator.of(ctx).pop();
                          _showTranslation(text);
                        }
                      },
                      icon: const Icon(Icons.translate, color: Colors.white),
                      label: const Text(
                        '翻译',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3457D5),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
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
                        max: 28,
                        divisions: 14,
                        activeColor: const Color(0xFF3457D5),
                        onChanged: (v) {
                          setSheetState(() => _fontSize = v);
                          setState(() {});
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
                        },
                      ),
                    ),
                    SizedBox(width: 40, child: Text('${_lineHeight.toStringAsFixed(1)}', textAlign: TextAlign.right)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF8F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black87, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.book.title,
              style: const TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              widget.book.author,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.format_size, color: Color(0xFF3457D5)),
            onPressed: _showFontSettings,
            tooltip: '字号',
          ),
          IconButton(
            icon: const Icon(Icons.list, color: Color(0xFF3457D5)),
            onPressed: _showChapterList,
            tooltip: '目录',
          ),
          IconButton(
            icon: const Icon(Icons.search, color: Color(0xFF3457D5)),
            onPressed: _showReadingActions,
            tooltip: '查词 / 翻译',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3457D5)))
          : _totalChapters == 0
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.error_outline, size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 16),
                        Text(
                          '无法解析此书籍内容',
                          style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '请检查文件格式，目前支持 EPUB / MOBI / AZW3。',
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : _buildContent(),
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  Widget _buildContent() {
    // 使用 WebView 渲染
    _ensureWebView();
    return WebViewWidget(
      controller: _webController!,
    );
  }

  Widget _buildBottomBar() {
    final total = _totalChapters;
    final progress = total > 0 ? (_currentChapter + 1) / total : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 10,
        bottom: MediaQuery.of(context).padding.bottom + 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, size: 30, color: Color(0xFF3457D5)),
                onPressed: _currentChapter > 0 ? () => _goToChapter(_currentChapter - 1) : null,
              ),
              Expanded(
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.grey.shade200,
                      valueColor: const AlwaysStoppedAnimation(Color(0xFF3457D5)),
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_currentChapter + 1} / $total · ${_currentChapterTitle()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, size: 30, color: Color(0xFF3457D5)),
                onPressed:
                    _currentChapter < total - 1 ? () => _goToChapter(_currentChapter + 1) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
