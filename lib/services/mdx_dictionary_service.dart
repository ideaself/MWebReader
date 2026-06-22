import 'package:dict_reader/dict_reader.dart';
import '../models/dictionary.dart';
import 'storage_service.dart';

class MdxQueryResult {
  final String queriedWord;
  final String matchedWord;
  final String definition;
  final String? phonetic;
  final String dictionaryName;
  final String? dictId;

  MdxQueryResult({
    required this.queriedWord,
    required this.matchedWord,
    required this.definition,
    this.phonetic,
    required this.dictionaryName,
    this.dictId,
  });
}

class MdxDictionaryService {
  static final MdxDictionaryService _instance = MdxDictionaryService._internal();
  factory MdxDictionaryService() => _instance;
  MdxDictionaryService._internal();

  final Map<String, DictReader> _readers = {};
  final StorageService _storage = StorageService();

  Future<DictReader?> openDictionary(LocalDictionary dict) async {
    if (_readers.containsKey(dict.id)) return _readers[dict.id];
    try {
      // ignore: avoid_print
      print('[MDX] opening "${dict.name}" at ${dict.filePath}');
      final reader = DictReader(dict.filePath);
      await reader.initDict();
      // ignore: avoid_print
      print('[MDX] opened "${dict.name}", entries=${reader.numEntries}');
      _readers[dict.id] = reader;
      return reader;
    } catch (e) {
      // ignore: avoid_print
      print('[MDX] openDictionary error: $e');
      return null;
    }
  }

  Future<void> closeDictionary(String id) async {
    final reader = _readers[id];
    if (reader != null) {
      try { await reader.close(); } catch (_) {}
      _readers.remove(id);
    }
  }

  Future<void> closeAll() async {
    for (final reader in _readers.values) {
      try { await reader.close(); } catch (_) {}
    }
    _readers.clear();
  }

  String? _extractPhonetic(String definition) {
    try {
      final m = RegExp(r'\[([^\]]{1,40})\]').firstMatch(definition);
      return m?.group(1);
    } catch (_) {
      return null;
    }
  }

  /// 从 definition 中提取 @@@LINK=xxx 的目标词
  String? _extractLinkTarget(String definition) {
    // 使用正则匹配 @@@LINK=xxx，可以处理前后有空白或HTML标签的情况
    final pattern = RegExp(r'@@@LINK\s*=\s*(\S+)', caseSensitive: false);
    final match = pattern.firstMatch(definition);
    if (match != null) {
      return match.group(1)?.trim();
    }
    return null;
  }

  /// 检查 definition 是否是纯 @@@LINK 条目（没有其他实质性内容）
  bool _isPureLinkEntry(String definition) {
    // 移除HTML标签后检查
    final textOnly = definition.replaceAll(RegExp(r'<[^>]+>'), '').trim();
    // 如果去除标签后只剩下 @@@LINK=xxx 或非常短的内容，认为是纯跳转
    if (textOnly.startsWith('@@@LINK=')) return true;
    if (textOnly.contains('@@@LINK=') && textOnly.length < 50) return true;
    return false;
  }

  /// 读取并解析一个词。如果是 @@@LINK=xxx，则递归解析目标词。
  Future<MdxQueryResult?> _readWordAtOffset(
    DictReader reader,
    LocalDictionary dict,
    String originalWord,
    String displayWord,
    dynamic offset, {
    int maxHops = 5,
  }) async {
    if (maxHops <= 0) return null;
    if (offset == null) return null;

    try {
      final definition = await reader.readOneMdx(offset);
      // ignore: avoid_print
      print('[MDX] readOneMdx($offset) => len=${definition.length}, empty=${definition.isEmpty}');
      if (definition.isEmpty) return null;

      // 检测是否是 @@@LINK 跳转条目
      final linkTarget = _extractLinkTarget(definition);
      if (linkTarget != null && _isPureLinkEntry(definition)) {
        if (linkTarget.isEmpty || linkTarget.toLowerCase() == displayWord.toLowerCase()) {
          // 避免无限循环
          return MdxQueryResult(
            queriedWord: originalWord,
            matchedWord: displayWord,
            definition: definition,
            phonetic: _extractPhonetic(definition),
            dictionaryName: dict.name,
            dictId: dict.id,
          );
        }

        // 递归查询目标词
        final linkOffset = await reader.locate(linkTarget);
        if (linkOffset != null) {
          return _readWordAtOffset(
            reader, dict, originalWord, linkTarget, linkOffset,
            maxHops: maxHops - 1,
          );
        }

        // 尝试用 search 查找
        try {
          final searchKeys = reader.search(linkTarget, limit: 5);
          for (final key in searchKeys) {
            if (key.toLowerCase() == linkTarget.toLowerCase()) {
              final sOffset = await reader.locate(key);
              if (sOffset != null) {
                return _readWordAtOffset(
                  reader, dict, originalWord, key, sOffset,
                  maxHops: maxHops - 1,
                );
              }
            }
          }
        } catch (_) {}

        // 跳转目标找不到，返回原始链接文本
        return MdxQueryResult(
          queriedWord: originalWord,
          matchedWord: linkTarget,
          definition: definition,
          phonetic: null,
          dictionaryName: dict.name,
          dictId: dict.id,
        );
      }

      // 普通词条，直接返回
      return MdxQueryResult(
        queriedWord: originalWord,
        matchedWord: displayWord,
        definition: definition,
        phonetic: _extractPhonetic(definition),
        dictionaryName: dict.name,
        dictId: dict.id,
      );
    } catch (_) {
      return null;
    }
  }

  /// 查询一个词。
  Future<MdxQueryResult?> _lookupInReader(
    DictReader reader,
    LocalDictionary dict,
    String word,
  ) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return null;

    // ignore: avoid_print
    print('[MDX] lookup "$trimmed"');

    // Strategy 1: 精确匹配
    try {
      final offset = await reader.locate(trimmed);
      // ignore: avoid_print
      print('[MDX] locate("$trimmed") => $offset');
      if (offset != null) {
        final result = await _readWordAtOffset(reader, dict, trimmed, trimmed, offset);
        if (result != null) return result;
      }
    } catch (e) {
      // ignore: avoid_print
      print('[MDX] locate error: $e');
    }

    // Strategy 2: 小写
    try {
      final lower = trimmed.toLowerCase();
      if (lower != trimmed) {
        final offset = await reader.locate(lower);
        if (offset != null) {
          final result = await _readWordAtOffset(reader, dict, trimmed, lower, offset);
          if (result != null) return result;
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('[MDX] lowercase error: $e');
    }

    // Strategy 3: 首字母大写
    try {
      final upper = trimmed.substring(0, 1).toUpperCase() +
          trimmed.substring(1).toLowerCase();
      if (upper != trimmed && upper != trimmed.toLowerCase()) {
        final offset = await reader.locate(upper);
        if (offset != null) {
          final result = await _readWordAtOffset(reader, dict, trimmed, upper, offset);
          if (result != null) return result;
        }
      }
    } catch (_) {}

    // Strategy 4: search() 搜索
    try {
      final keys = reader.search(trimmed, limit: 10);
      for (final key in keys) {
        if (key.toLowerCase() == trimmed.toLowerCase()) {
          final offset = await reader.locate(key);
          if (offset != null) {
            final result = await _readWordAtOffset(reader, dict, trimmed, key, offset);
            if (result != null) return result;
          }
        }
      }
      if (keys.isNotEmpty) {
        final firstKey = keys.first;
        final offset = await reader.locate(firstKey);
        if (offset != null) {
          final result = await _readWordAtOffset(reader, dict, trimmed, firstKey, offset);
          if (result != null) return result;
        }
      }
    } catch (_) {}

    return null;
  }

  Future<MdxQueryResult?> lookup(String word) async {
    final dicts = await _storage.getDictionaries();
    if (dicts.isEmpty) return null;

    final defaultId = await _storage.getDefaultDictionaryId();

    if (defaultId != null) {
      final defaultDict = dicts.firstWhere((d) => d.id == defaultId, orElse: () => dicts.first);
      final reader = await openDictionary(defaultDict);
      if (reader != null) {
        final result = await _lookupInReader(reader, defaultDict, word);
        if (result != null) return result;
      }
    }

    for (final dict in dicts) {
      if (dict.id == defaultId) continue;
      final reader = await openDictionary(dict);
      if (reader == null) continue;
      final result = await _lookupInReader(reader, dict, word);
      if (result != null) return result;
    }

    return null;
  }

  Future<Map<String, int>?> getDictionarySummary(String id) async {
    final reader = _readers[id];
    if (reader == null) return null;
    return {'entries': reader.numEntries};
  }

  Future<List<String>> getSampleEntries(String id, {int limit = 10}) async {
    final reader = _readers[id];
    if (reader == null) return [];
    try {
      final results = <String>[];
      for (final prefix in ['a', 'b', 'th', 'the', 'go']) {
        try {
          final found = reader.search(prefix, limit: 3);
          results.addAll(found);
          if (results.length >= limit) break;
        } catch (_) {}
      }
      return results.take(limit).toList();
    } catch (e) {
      return [];
    }
  }

  bool isOpen(String id) => _readers.containsKey(id);
}
