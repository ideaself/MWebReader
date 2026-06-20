import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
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
    setState(() {
      _hasLocal = hasDict;
      _useLocal = hasDict && useLocalSetting;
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

        final reader = await _mdx.openDictionary(dict);
        if (reader != null) {
          _entryCount = reader.numEntries;
          try {
            _sampleEntries = reader.search('a', limit: 8).take(8).toList();
          } catch (_) {}

          final result = await _mdx.lookup(queryWord);
          if (mounted) {
            if (result != null) {
              setState(() {
                _localResult = result;
                _loading = false;
              });
              return;
            }
          }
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

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 560, maxWidth: 420),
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
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 4),
                      hintText: '输入单词...',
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
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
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

            const Divider(height: 1),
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
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.phonetic.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                entry.phonetic,
                style: const TextStyle(
                  color: Colors.grey,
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
                color: const Color(0xFFF5F7FF),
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
                              style: const TextStyle(color: Colors.grey, fontSize: 13)),
                          Expanded(
                            child: Text(
                              meaning.definitions[i],
                              style: const TextStyle(fontSize: 13, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (meaning.examples.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '"${meaning.examples.first}"',
                      style: const TextStyle(
                        color: Colors.grey,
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

  Widget _buildLocalResult() {
    if (_localResult == null) return const SizedBox.shrink();
    final result = _localResult!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 如果匹配到的词和用户查的不一样，显示小字提示
        if (result.matchedWord != result.queriedWord)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '匹配: ${result.matchedWord}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black45,
              ),
            ),
          ),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: WebViewWidget(
                controller: WebViewController()
                  ..setJavaScriptMode(JavaScriptMode.unrestricted)
                  ..setBackgroundColor(Colors.white)
                  ..loadHtmlString(result.definition),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
