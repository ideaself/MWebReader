import 'dart:io';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/vocabulary_item.dart';
import '../services/dictionary_service.dart';
import '../services/mdx_dictionary_service.dart';
import '../services/storage_service.dart';

class DictionaryDialog extends StatefulWidget {
  final String word;

  const DictionaryDialog({super.key, required this.word});

  @override
  State<DictionaryDialog> createState() => _DictionaryDialogState();
}

class _DictionaryDialogState extends State<DictionaryDialog> {
  final _storage = StorageService();
  final _mdx = MdxDictionaryService();

  late final TextEditingController _wordController;
  final FocusNode _focusNode = FocusNode();

  DictionaryEntry? _onlineEntry;
  MdxQueryResult? _localResult;
  String? _dictName;
  int? _entryCount;
  List<String>? _sampleEntries;
  bool _loading = true;
  String? _error;
  bool _hasLocal = false;
  bool _useLocal = true;
  String? _dictCss;
  bool _darkMode = false;

  @override
  void initState() {
    super.initState();
    _wordController = TextEditingController(text: widget.word);
    _init();
  }

  @override
  void dispose() {
    _wordController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final useLocalSetting = await _storage.getUseLocalDictionary();
    final dicts = await _storage.getDictionaries();
    final defaultId = await _storage.getDefaultDictionaryId();
    final hasDict = defaultId != null && dicts.isNotEmpty;
    final darkMode = await _storage.getDarkMode();
    setState(() {
      _hasLocal = hasDict;
      _useLocal = hasDict && useLocalSetting;
      _darkMode = darkMode;
    });
    await _fetch();
  }

  Future<void> _fetch() async {
    if (!mounted) return;
    final queryWord = _wordController.text.trim();
    if (queryWord.isEmpty) {
      setState(() {
        _loading = false;
        _error = '请输入要查询的单词';
        _localResult = null;
        _onlineEntry = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _localResult = null;
      _onlineEntry = null;
    });

    if (_useLocal && _hasLocal) {
      final dicts = await _storage.getDictionaries();
      final defaultId = await _storage.getDefaultDictionaryId();
      if (defaultId != null && dicts.isNotEmpty) {
        final dict = dicts.firstWhere((d) => d.id == defaultId, orElse: () => dicts.first);
        _dictName = dict.name;
        // ignore: avoid_print
        print('[DictDialog] dict="${dict.name}" path="${dict.filePath}"');

        // Load CSS file if available
        if (_dictCss == null) {
          String? cssPath = dict.cssPath;
          // Auto-detect CSS if not stored
          if (cssPath == null) {
            final baseName = dict.filePath.replaceAll(RegExp(r'\.mdx$', caseSensitive: false), '');
            final autoCss = '$baseName.css';
            if (await File(autoCss).exists()) {
              cssPath = autoCss;
            }
          }
          if (cssPath != null) {
            try {
              final cssFile = File(cssPath);
              if (await cssFile.exists()) {
                _dictCss = await cssFile.readAsString();
                // ignore: avoid_print
                print('[DictDialog] loaded CSS: ${_dictCss!.length} chars');
              }
            } catch (e) {
              // ignore: avoid_print
              print('[DictDialog] CSS load error: $e');
            }
          }
        }

        final reader = await _mdx.openDictionary(dict);
        if (reader != null) {
          _entryCount = reader.numEntries;
          // ignore: avoid_print
          print('[DictDialog] reader opened, entries=$_entryCount');
          try {
            _sampleEntries = reader.search('a', limit: 8).take(8).toList();
          } catch (e) {
            // ignore: avoid_print
            print('[DictDialog] search error: $e');
          }

          final result = await _mdx.lookup(queryWord);
          // ignore: avoid_print
          print('[DictDialog] lookup "$queryWord" => ${result != null ? "FOUND" : "null"}');
          if (result != null) {
            // ignore: avoid_print
            print('[DictDialog] matched="${result.matchedWord}" def=${result.definition.substring(0, result.definition.length.clamp(0, 80))}');
          }
          if (mounted) {
            if (result != null) {
              setState(() {
                _localResult = result;
                _loading = false;
              });
              return;
            }
          }
        } else {
          // ignore: avoid_print
          print('[DictDialog] reader is NULL - openDictionary failed');
        }

        final service = DictionaryService();
        final online = await service.lookup(queryWord);
        if (mounted) {
          setState(() {
            _onlineEntry = online;
            _loading = false;
            if (online == null) {
              _error = '本地词典未找到该词，可切换到在线查询';
            }
          });
        }
        return;
      }
    }

    final service = DictionaryService();
    final result = await service.lookup(queryWord);
    if (mounted) {
      setState(() {
        _onlineEntry = result;
        _loading = false;
        if (result == null) {
          _error = '在线词典未找到该词';
        }
      });
    }
  }

  Future<void> _toggleSource(bool newValue) async {
    setState(() {
      _useLocal = newValue;
    });
    await _storage.setUseLocalDictionary(newValue);
    await _fetch();
  }

  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'&nbsp;'), ' ')
        .replaceAll(RegExp(r'&amp;'), '&')
        .replaceAll(RegExp(r'&lt;'), '<')
        .replaceAll(RegExp(r'&gt;'), '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _addVocabulary() async {
    final word = _wordController.text.trim().toLowerCase();
    if (word.isEmpty) return;

    // 检查是否已存在
    final existing = await _storage.getVocabulary();
    final alreadyExists = existing.any((item) => item.word.toLowerCase() == word);

    String definition = '';
    if (_localResult != null) {
      definition = _stripHtml(_localResult!.definition);
    } else if (_onlineEntry != null) {
      final meanings = _onlineEntry!.meanings;
      if (meanings.isNotEmpty) {
        final first = meanings.first;
        definition = '${first.partOfSpeech}: ${first.definitions.join('; ')}';
      }
    }

    if (definition.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('请先查询单词释义'),
            duration: Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    if (alreadyExists) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('「$word」已在生词本中'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final item = VocabularyItem(
      id: 'v_${DateTime.now().millisecondsSinceEpoch}_${DateTime.now().microsecondsSinceEpoch}',
      word: word,
      definition: definition,
      createdAt: DateTime.now(),
    );

    await _storage.addVocabulary(item);
    if (mounted) {
      Navigator.of(context).pop();
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已添加「$word」到生词本'),
            duration: const Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomViewPadding = MediaQuery.of(context).viewPadding.bottom;
    final bgColor = _darkMode ? const Color(0xFF1A1A2E) : Colors.white;
    final textColor = _darkMode ? Colors.white : Colors.black87;
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black45;
    
    return Dialog(
      insetPadding: EdgeInsets.only(
        left: 2,
        right: 2,
        top: 0,
        bottom: -bottomViewPadding,
      ),
      backgroundColor: bgColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: screenWidth - 4,
        height: screenHeight * 0.4 + bottomViewPadding,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏：单词 + 本地/在线切换 + 搜索 + 关闭
            Row(
              children: [
                const Icon(Icons.menu_book, color: Color(0xFF3457D5), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _wordController,
                    focusNode: _focusNode,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      hintText: '输入单词...',
                      hintStyle: TextStyle(color: subtitleColor),
                    ),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _fetch(),
                  ),
                ),
                const SizedBox(width: 8),
                // 本地/在线切换按钮（小胶囊样式）
                if (_hasLocal)
                  GestureDetector(
                    onTap: () => _toggleSource(!_useLocal),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _useLocal
                            ? const Color(0xFF3457D5)
                            : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _useLocal ? '本地' : '在线',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _useLocal ? Colors.white : Colors.black54,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.search, size: 20, color: Color(0xFF3457D5)),
                  onPressed: _fetch,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
                if (_wordController.text.trim().isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.bookmark_add, size: 20, color: Color(0xFFE88D2E)),
                    tooltip: '添加生词',
                    onPressed: _addVocabulary,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                IconButton(
                  icon: Icon(Icons.close, size: 20, color: textColor),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),

            // 词典名称
            if (_dictName != null && _useLocal)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Text(
                  _dictName!,
                  style: const TextStyle(fontSize: 11, color: Colors.black45),
                ),
              )
            else
              const SizedBox(height: 4),

            Divider(height: 1, color: _darkMode ? Colors.white24 : Colors.grey.shade300),
            const SizedBox(height: 8),

            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              _buildErrorState()
            else
              Expanded(
                child: _localResult != null
                    ? _buildLocalResult()
                    : _buildOnlineResult(),
              ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 10),
          const Icon(Icons.search_off, size: 48, color: Colors.black26),
          const SizedBox(height: 12),
          Text(
            _error ?? '未找到释义',
            style: const TextStyle(fontSize: 14, color: Colors.black54),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () {
                  final lower = _wordController.text.trim().toLowerCase();
                  if (lower != _wordController.text.trim()) {
                    _wordController.text = lower;
                    _fetch();
                  }
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('转小写重试', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 8),
              if (_hasLocal)
                TextButton(
                  onPressed: () => _toggleSource(!_useLocal),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _useLocal ? '切换到在线' : '切换到本地',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_entryCount != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '词典信息: $_dictName',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '条目数: $_entryCount',
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                  if (_sampleEntries != null && _sampleEntries!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    const Text(
                      '示例词条（点击可直接查询）:',
                      style: TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: _sampleEntries!
                          .map((e) => GestureDetector(
                                onTap: () {
                                  _wordController.text = e;
                                  _fetch();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(color: Colors.grey.shade300),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    e,
                                    style: const TextStyle(fontSize: 11, color: Colors.black87),
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildOnlineResult() {
    if (_onlineEntry == null) return const SizedBox.shrink();
    final entry = _onlineEntry!;
    final meaningBg = _darkMode ? const Color(0xFF2A2A3E) : const Color(0xFFF5F7FF);
    final definitionColor = _darkMode ? Colors.white70 : Colors.black87;
    
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.phonetic.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                entry.phonetic,
                style: TextStyle(
                  color: _darkMode ? Colors.white54 : Colors.grey,
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          for (final meaning in entry.meanings) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: meaningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meaning.partOfSpeech,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF3457D5),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (int i = 0; i < meaning.definitions.take(3).length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i + 1}. ',
                              style: TextStyle(color: _darkMode ? Colors.white38 : Colors.grey, fontSize: 13)),
                          Expanded(
                            child: Text(
                              meaning.definitions[i],
                              style: TextStyle(fontSize: 13, height: 1.4, color: definitionColor),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (meaning.examples.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '"${meaning.examples.first}"',
                      style: TextStyle(
                        color: _darkMode ? Colors.white38 : Colors.grey,
                        fontStyle: FontStyle.italic,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  String _convertMdxTags(String text) {
    final buf = StringBuffer();
    final segments = text.split(RegExp(r'`\d+`'));
    final tags = RegExp(r'`(\d+)`').allMatches(text).toList();
    for (var i = 0; i < segments.length; i++) {
      buf.write(segments[i]);
      if (i < tags.length) {
        final tagNum = int.tryParse(tags[i].group(1) ?? '') ?? -1;
        switch (tagNum) {
          case 0:
            break;
          case 1:
            buf.write('<b>');
            break;
          case 2:
            buf.write('<i>');
            break;
          case 3:
            buf.write('<font color="red">');
            break;
          case 4:
            buf.write('<font color="blue">');
            break;
          case 5:
            buf.write('<br>');
            break;
          default:
            buf.write('<span class="mdx-tag-$tagNum">');
            break;
        }
      }
    }
    final result = buf.toString();
    if (!result.contains('`')) return result;
    return result.replaceAll(RegExp(r'`\d+`'), '');
  }

  String _wrapMdxHtml(String rawHtml) {
    var html = _convertMdxTags(rawHtml.trim());
    // 去掉引用外部 CSS/JS 的标签（WebView 无法加载）
    html = html.replaceAll(RegExp(r'<link[^>]*href="[^"]*\.css"[^>]*/?\s*>', caseSensitive: false), '');
    html = html.replaceAll(RegExp(r"""<link[^>]*href='[^']*\.css'[^>]*/?\s*>""", caseSensitive: false), '');
    html = html.replaceAll(RegExp(r'<link[^>]*rel="stylesheet"[^>]*/?\s*>', caseSensitive: false), '');
    html = html.replaceAll(RegExp(r"""<link[^>]*rel='stylesheet'[^>]*/?\s*>""", caseSensitive: false), '');
    html = html.replaceAll(RegExp(r'<script[^>]*src="[^"]*"[^>]*>.*?</script>', caseSensitive: false, dotAll: true), '');
    html = html.replaceAll(RegExp(r"""<script[^>]*src='[^']*'[^>]*>.*?</script>""", caseSensitive: false, dotAll: true), '');
    html = html.replaceAll(RegExp(r'<script[^>]*/?\s*>', caseSensitive: false), '');
    html = html.trim();

    final bgColor = _darkMode ? '#1a1a2e' : '#ffffff';
    final textColor = _darkMode ? '#e0e0e0' : '#333';
    final textLight = _darkMode ? '#aaaaaa' : '#666';

    // 使用词典自带的 CSS 文件（如 oald10.css）
    if (_dictCss != null && _dictCss!.isNotEmpty) {
      return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<link rel="stylesheet" type="text/css" href="oald10.css">
<style>
$_dictCss
body { margin: 0; padding: 10px 12px; background-color: $bgColor; color: $textColor; }
img { max-width: 100%; height: auto; }
</style>
</head>
<body>
$html
</body>
</html>''';
    }

    // 无 CSS 文件时使用通用样式
    // ignore: avoid_print
    print('[MDX] after strip: ${html.substring(0, html.length.clamp(0, 200))}');
    if (html.toLowerCase().contains('<html') && html.toLowerCase().contains('<body')) {
      return html;
    }
    return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<style>
:root {
  --accent: #3457D5;
  --accent-light: rgba(52,87,213,0.08);
  --text: $textColor;
  --text-light: $textLight;
  --bg-phonetic: ${_darkMode ? '#2a2a3e' : '#f0f4ff'};
  --border: ${_darkMode ? '#444' : '#e0e0e0'};
}
* { box-sizing: border-box; }
body {
  margin: 0;
  padding: 10px 12px;
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", sans-serif;
  font-size: 14px;
  line-height: 1.65;
  color: var(--text);
  background-color: $bgColor;
  word-wrap: break-word;
  overflow-wrap: break-word;
  -webkit-text-size-adjust: 100%;
}
.mdx-content { padding: 0; }

/* ===== 词条标题 ===== */
.mdx-content .word, .mdx-content .hw, .mdx-content .headword,
.mdx-content .title, .mdx-content .entry-header {
  font-size: 20px;
  font-weight: 700;
  color: var(--accent);
  margin-bottom: 4px;
}

/* ===== 音标 ===== */
.mdx-content .phonetic, .mdx-content .pron, .mdx-content .pronunciation,
.mdx-content .pos_header, .mdx-content .ipa {
  display: inline-block;
  font-size: 13px;
  color: var(--text-light);
  font-style: italic;
  background: var(--bg-phonetic);
  padding: 2px 8px;
  border-radius: 4px;
  margin: 2px 4px 2px 0;
}
.mdx-content .phonetic::before { content: '/'; }
.mdx-content .phonetic::after { content: '/'; }

/* ===== 词性 ===== */
.mdx-content .pos, .mdx-content .pos_rel, .mdx-content .grammar,
.mdx-content .word_pos, .mdx-content .speech, .mdx-content .gram_label {
  display: inline-block;
  font-size: 12px;
  font-weight: 600;
  color: var(--accent);
  background: var(--accent-light);
  padding: 1px 7px;
  border-radius: 3px;
  margin: 4px 4px 4px 0;
}

/* ===== 释义 / 翻译 ===== */
.mdx-content .def, .mdx-content .trans, .mdx-content .meaning,
.mdx-content .definition, .mdx-content .tran, .mdx-content .cn,
.mdx-content .def-content, .mdx-content .mean {
  display: block;
  margin: 5px 0;
  line-height: 1.6;
}
.mdx-content .def b, .mdx-content .trans b,
.mdx-content .meaning b, .mdx-content .definition b {
  font-weight: 600;
}

/* ===== 例句 ===== */
.mdx-content .example, .mdx-content .eg, .mdx-content .x_eg,
.mdx-content .sentence, .mdx-content .examp {
  display: block;
  margin: 4px 0 4px 8px;
  padding: 4px 10px;
  border-left: 3px solid var(--accent);
  background: var(--accent-light);
  border-radius: 0 4px 4px 0;
  font-style: italic;
  color: var(--text-light);
  font-size: 13px;
}
.mdx-content .example::before { content: '\\201C'; }
.mdx-content .example::after { content: '\\201D'; }

/* ===== 标签 / 注释 ===== */
.mdx-content .label, .mdx-content .tag, .mdx-content .note,
.mdx-content .domain, .mdx-content .register, .mdx-content .usage,
.mdx-content .ref, .mdx-content .coll {
  display: inline-block;
  font-size: 11px;
  color: #888;
  margin: 0 3px;
  padding: 0 4px;
  border: 1px solid #ddd;
  border-radius: 3px;
  vertical-align: middle;
}

/* ===== 同义/反义 ===== */
.mdx-content .syn, .mdx-content .ant, .mdx-content .similar,
.mdx-content .opposite, .mdx-content .related {
  display: inline-block;
  font-size: 13px;
  color: var(--text-light);
  margin: 2px 4px 2px 0;
}
.mdx-content .syn::before { content: '≈ '; }
.mdx-content .ant::before { content: '≠ '; }

/* ===== 义项分组 ===== */
.mdx-content .sense, .mdx-content .dsense, .mdx-content .entry,
.mdx-content .block, .mdx-content .cdef {
  margin: 8px 0;
  padding: 6px 0;
  border-bottom: 1px solid var(--border);
}
.mdx-content .sense:last-child, .mdx-content .dsense:last-child,
.mdx-content .entry:last-child, .mdx-content .block:last-child {
  border-bottom: none;
}

/* ===== 交叉引用 ===== */
.mdx-content .xref, .mdx-content .see, .mdx-content .cf,
.mdx-content .ref_word {
  color: var(--accent);
  cursor: pointer;
  text-decoration: none;
}
.mdx-content .xref:hover, .mdx-content .see:hover { text-decoration: underline; }

/* ===== 缩写 / 来源 ===== */
.mdx-content .abbrev, .mdx-content .abbr {
  font-size: 12px;
  color: #999;
}
.mdx-content .origin, .mdx-content .etym, .mdx-content .derivation {
  display: block;
  font-size: 12px;
  color: #999;
  margin: 4px 0;
  padding-left: 8px;
  border-left: 2px solid #ddd;
}

/* ===== 基础 HTML 排版 ===== */
.mdx-content b, .mdx-content strong { font-weight: 700; color: #1a1a1a; }
.mdx-content i, .mdx-content em { font-style: italic; color: #555; }
.mdx-content u { text-decoration: underline; }
.mdx-content s, .mdx-content strike, .mdx-content del { text-decoration: line-through; color: #999; }
.mdx-content sup { font-size: 0.75em; vertical-align: super; }
.mdx-content sub { font-size: 0.75em; vertical-align: sub; }

/* font 标签 (MDX 常用) */
.mdx-content font[color] { color: inherit !important; }
.mdx-content font[size="1"] { font-size: 11px; }
.mdx-content font[size="2"] { font-size: 12px; }
.mdx-content font[size="3"] { font-size: 14px; }
.mdx-content font[size="4"] { font-size: 16px; }
.mdx-content font[size="5"] { font-size: 18px; }
.mdx-content font[size="6"] { font-size: 20px; }
.mdx-content font[size="7"] { font-size: 22px; }

.mdx-content h1, .mdx-content h2, .mdx-content h3, .mdx-content h4 {
  margin: 10px 0 4px 0;
  color: #1a1a1a;
  line-height: 1.3;
}
.mdx-content h1 { font-size: 19px; }
.mdx-content h2 { font-size: 17px; }
.mdx-content h3 { font-size: 15px; }
.mdx-content h4 { font-size: 14px; }

.mdx-content p { margin: 5px 0; }
.mdx-content br { content: ''; display: block; margin: 2px 0; }

.mdx-content ul, .mdx-content ol { margin: 5px 0 5px 18px; padding: 0; }
.mdx-content li { margin: 2px 0; }

.mdx-content dl { margin: 5px 0; }
.mdx-content dt { font-weight: 700; margin-top: 6px; }
.mdx-content dd { margin-left: 14px; margin-bottom: 3px; }

.mdx-content blockquote {
  margin: 6px 0;
  padding: 4px 12px;
  border-left: 3px solid var(--accent);
  background: var(--accent-light);
  border-radius: 0 4px 4px 0;
  color: var(--text-light);
  font-style: italic;
}

.mdx-content hr {
  border: none;
  border-top: 1px solid var(--border);
  margin: 8px 0;
}

.mdx-content a {
  color: var(--accent);
  text-decoration: none;
}
.mdx-content a:hover { text-decoration: underline; }

.mdx-content table {
  border-collapse: collapse;
  margin: 6px 0;
  width: 100%;
}
.mdx-content td, .mdx-content th {
  border: 1px solid #ddd;
  padding: 3px 7px;
  text-align: left;
  font-size: 13px;
}
.mdx-content th { background-color: #f5f5f5; font-weight: 600; }

.mdx-content img {
  max-width: 100%;
  height: auto;
  border-radius: 4px;
  margin: 4px 0;
}

/* ===== 牛津词典 (OALD) 专用 ===== */
.oald { font-size: 14px; line-height: 1.6; }
.oald .entry { margin-bottom: 12px; padding-bottom: 8px; border-bottom: 1px solid var(--border); }
.oald .entry:last-child { border-bottom: none; }
.oald .top-container { margin-bottom: 4px; }
.oald .top-g { font-size: 13px; color: var(--text-light); font-style: italic; margin: 2px 0; }
.oald .symbols { display: inline; }
.oald .pos { display: inline-block; font-size: 12px; font-weight: 600; color: var(--accent); background: var(--accent-light); padding: 1px 7px; border-radius: 3px; margin: 2px 4px 2px 0; }
.oald .def { display: block; margin: 5px 0; line-height: 1.6; }
.oald .def b { font-weight: 600; }
.oald .example { display: block; margin: 4px 0 4px 8px; padding: 4px 10px; border-left: 3px solid var(--accent); background: var(--accent-light); border-radius: 0 4px 4px 0; font-style: italic; color: var(--text-light); font-size: 13px; }
.oald .example::before { content: '\\201C'; }
.oald .example::after { content: '\\201D'; }
.oald .collapse { margin: 4px 0; }
.oald .sense { margin: 6px 0; padding: 4px 0; border-bottom: 1px solid #f0f0f0; }
.oald .sense:last-child { border-bottom: none; }
.oald .guideword { display: inline-block; font-size: 12px; font-weight: 700; color: var(--accent); margin-right: 6px; }
.oald .label { display: inline-block; font-size: 11px; color: #888; margin: 0 3px; padding: 0 4px; border: 1px solid #ddd; border-radius: 3px; }
.oald .cf { color: var(--accent); cursor: pointer; }
.oald .oa { font-style: italic; color: var(--text-light); }
.oald .op { font-style: italic; color: var(--text-light); }
.oald .xh { color: var(--accent); }
.oald .dl { margin: 4px 0 4px 16px; }
.oald .li { margin: 2px 0; }
.oald . gram { font-style: italic; color: var(--text-light); }
.oald .ox3ks { margin: 4px 0; }
.oald .vir { color: var(--text-light); }
.oald .hw { font-size: 18px; font-weight: 700; color: var(--accent); }
.oald .phons { font-size: 13px; color: var(--text-light); }
.oald .pron { font-size: 13px; color: var(--text-light); }
.oald .a { font-size: 12px; color: #888; }
.oald .c { font-size: 12px; color: var(--accent); }
.oald .d { display: block; margin: 3px 0; }
.oald .dno { font-size: 12px; color: #999; }
.oald .form { font-style: italic; }
.oald .un { text-decoration: underline; }
.oald .bold { font-weight: 700; }
.oald .italic { font-style: italic; }
.oald .x { color: var(--accent); }
.oald .cx { color: var(--text-light); }
</style>
</head>
<body>
<div class="mdx-content">$rawHtml</div>
</body>
</html>''';
  }

  Widget _buildLocalResult() {
    if (_localResult == null) return const SizedBox.shrink();
    final result = _localResult!;
    final containerBg = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    final containerBorder = _darkMode ? Colors.white24 : Colors.grey.shade200;
    final matchColor = _darkMode ? Colors.white54 : Colors.black45;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.matchedWord != result.queriedWord)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '匹配: ${result.matchedWord}',
              style: TextStyle(
                fontSize: 12,
                color: matchColor,
              ),
            ),
          ),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: containerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: containerBorder),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: WebViewWidget(
                controller: WebViewController()
                  ..setJavaScriptMode(JavaScriptMode.unrestricted)
                  ..setBackgroundColor(containerBg)
                  ..setNavigationDelegate(NavigationDelegate(
                    onNavigationRequest: (request) {
                      if (request.url.startsWith('http')) {
                        return NavigationDecision.prevent;
                      }
                      return NavigationDecision.navigate;
                    },
                  ))
                  ..loadHtmlString(_wrapMdxHtml(result.definition)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
