import 'dart:convert';
import 'package:http/http.dart' as http;

class DictionaryEntry {
  final String word;
  final String phonetic;
  final List<Meaning> meanings;

  DictionaryEntry({
    required this.word,
    required this.phonetic,
    required this.meanings,
  });

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) {
    final meaningsJson = json['meanings'] as List? ?? [];
    String phonetic = '';
    if (json['phonetic'] != null) {
      phonetic = json['phonetic'] as String;
    } else if (json['phonetics'] != null) {
      final phonetics = json['phonetics'] as List;
      for (final p in phonetics) {
        if (p['text'] != null && (p['text'] as String).isNotEmpty) {
          phonetic = p['text'] as String;
          break;
        }
      }
    }
    return DictionaryEntry(
      word: json['word'] as String,
      phonetic: phonetic,
      meanings: meaningsJson
          .map((m) => Meaning.fromJson(m as Map<String, dynamic>))
          .toList(),
    );
  }
}

class Meaning {
  final String partOfSpeech;
  final List<String> definitions;
  final List<String> examples;

  Meaning({
    required this.partOfSpeech,
    required this.definitions,
    required this.examples,
  });

  factory Meaning.fromJson(Map<String, dynamic> json) {
    final defs = json['definitions'] as List? ?? [];
    final definitions = <String>[];
    final examples = <String>[];
    for (final d in defs) {
      final def = d['definition'];
      if (def != null) definitions.add(def as String);
      final ex = d['example'];
      if (ex != null) examples.add(ex as String);
    }
    return Meaning(
      partOfSpeech: json['partOfSpeech'] as String? ?? '',
      definitions: definitions,
      examples: examples,
    );
  }
}

enum DictionarySource {
  freeDictionary,  // dictionaryapi.dev (英英)
  bing,            // Bing 词典 (英汉)
}

class DictionaryService {
  static const String freeDictionaryUrl = 'https://api.dictionaryapi.dev/api/v2/entries/en';
  
  // 有道词典 API (国内可用)
  static const String youdaoDictUrl = 'https://dict.youdao.com/jsonapi_s?doctype=json&jsonversion=4&le=en&q=';

  // Bing 词典 API
  static const String bingDictUrl = 'https://cn.bing.com/dict/search?q=';

  DictionarySource _source = DictionarySource.bing;

  DictionarySource get source => _source;

  void setSource(DictionarySource source) {
    _source = source;
  }

  Future<DictionaryEntry?> lookup(String word) async {
    if (word.trim().isEmpty) return null;
    
    // 先尝试有道词典（国内最稳定）
    final youdaoResult = await _lookupYoudao(word);
    if (youdaoResult != null) return youdaoResult;

    switch (_source) {
      case DictionarySource.freeDictionary:
        return _lookupFreeDictionary(word);
      case DictionarySource.bing:
        return _lookupBingDictionary(word);
    }
  }

  /// 有道词典 (国内可用)
  Future<DictionaryEntry?> _lookupYoudao(String word) async {
    try {
      final response = await http.get(
        Uri.parse('$youdaoDictUrl${Uri.encodeComponent(word.trim())}'),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        
        final ecDict = data['ec'];
        if (ecDict != null && ecDict['word'] != null) {
          final wordData = ecDict['word'] as Map<String, dynamic>;
          final List<dynamic> trs = wordData['trs'] ?? [];
          
          String phonetic = '';
          if (wordData['usphone'] != null) {
            phonetic = '/${wordData['usphone']}/';
          } else if (wordData['ukphone'] != null) {
            phonetic = '/${wordData['ukphone']}/';
          }
          
          final meanings = <Meaning>[];
          for (final tr in trs) {
            if (tr is Map<String, dynamic>) {
              final pos = tr['pos'] as String? ?? '';
              final tran = tr['tran'] as String? ?? '';
              if (tran.isNotEmpty) {
                meanings.add(Meaning(
                  partOfSpeech: pos,
                  definitions: [tran],
                  examples: [],
                ));
              }
            }
          }
          
          if (meanings.isNotEmpty) {
            return DictionaryEntry(
              word: word,
              phonetic: phonetic,
              meanings: meanings,
            );
          }
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Free Dictionary API (英英释义)
  Future<DictionaryEntry?> _lookupFreeDictionary(String word) async {
    final cleaned = word.trim().toLowerCase();
    try {
      final response = await http.get(
        Uri.parse('$freeDictionaryUrl/$cleaned'),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body) as List<dynamic>;
        if (data.isNotEmpty) {
          return DictionaryEntry.fromJson(data[0] as Map<String, dynamic>);
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Bing 词典 - 获取英汉释义
  Future<DictionaryEntry?> _lookupBingDictionary(String word) async {
    try {
      final response = await http.get(
        Uri.parse('$bingDictUrl${Uri.encodeComponent(word.trim())}'),
        headers: {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 10) AppleWebKit/537.36',
        },
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final html = response.body;
        return _parseBingDictHtml(word, html);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// 解析 Bing 词典 HTML
  DictionaryEntry? _parseBingDictHtml(String word, String html) {
    try {
      final meanings = <Meaning>[];

      // 查找释义区域
      final posPattern = RegExp(r'<span class="pos">(.*?)</span>');
      final defPattern = RegExp(r'<span class="def">(.*?)</span>', dotAll: true);
      final examplePattern = RegExp(r'<span class="b_reg">(.*?)</span>', dotAll: true);

      // 尝试提取词性
      final posMatches = posPattern.allMatches(html).toList();
      final defMatches = defPattern.allMatches(html).toList();
      final exampleMatches = examplePattern.allMatches(html).toList();

      if (posMatches.isEmpty && defMatches.isEmpty) {
        // 尝试备用解析方式
        return _parseBingDictFallback(word, html);
      }

      // 清理 HTML 标签获取纯文本
      String cleanText(String text) {
        return text
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .replaceAll('&nbsp;', ' ')
            .replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
      }

      // 组合释义
      final defs = <String>[];
      for (final match in defMatches) {
        final def = cleanText(match.group(1) ?? '');
        if (def.isNotEmpty) {
          defs.add(def);
        }
      }

      final examples = <String>[];
      for (final match in exampleMatches) {
        final ex = cleanText(match.group(1) ?? '');
        if (ex.isNotEmpty && ex.length > 5) {
          examples.add(ex);
        }
      }

      if (defs.isEmpty) {
        return _parseBingDictFallback(word, html);
      }

      final parts = <String>[];
      for (final match in posMatches) {
        final pos = cleanText(match.group(1) ?? '');
        if (pos.isNotEmpty && !parts.contains(pos)) {
          parts.add(pos);
        }
      }

      // 提取音标
      String phonetic = '';
      final phoneticPattern = RegExp(r'\[([^\]]+)\]|/([^/]+)/');
      final phoneticMatch = phoneticPattern.firstMatch(html);
      if (phoneticMatch != null) {
        phonetic = phoneticMatch.group(1) ?? phoneticMatch.group(2) ?? '';
      }

      meanings.add(Meaning(
        partOfSpeech: parts.isNotEmpty ? parts.first : '其他',
        definitions: defs.take(5).toList(),
        examples: examples.take(3).toList(),
      ));

      return DictionaryEntry(
        word: word,
        phonetic: phonetic,
        meanings: meanings,
      );
    } catch (e) {
      return _parseBingDictFallback(word, html);
    }
  }

  /// Bing 词典备用解析
  DictionaryEntry? _parseBingDictFallback(String word, String html) {
    try {
      // 移除 script 和 style 标签
      var text = html
          .replaceAll(RegExp(r'<script[^>]*>.*?</script>', dotAll: true), '')
          .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), '')
          .replaceAll(RegExp(r'<[^>]+>'), '\n')
          .replaceAll('&nbsp;', ' ')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .replaceAll(RegExp(r'\n+'), '\n')
          .trim();

      // 查找释义文本
      final lines = text.split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && l.length > 3)
          .take(20)
          .toList();

      // 查找包含中文释义的行
      final defs = <String>[];
      for (final line in lines) {
        // 如果行包含中文或者英文释义
        if (RegExp(r'[\u4e00-\u9fff}]').hasMatch(line) || 
            line.contains('.') && !line.contains('<')) {
          defs.add(line);
          if (defs.length >= 5) break;
        }
      }

      if (defs.isEmpty && lines.isNotEmpty) {
        defs.addAll(lines.take(5));
      }

      if (defs.isEmpty) return null;

      // 提取音标
      String phonetic = '';
      final phoneticPattern = RegExp(r'\[([^\]]+)\]|/([^/]+)/');
      final allText = html;
      final phoneticMatch = phoneticPattern.firstMatch(allText);
      if (phoneticMatch != null) {
        phonetic = phoneticMatch.group(1) ?? phoneticMatch.group(2) ?? '';
      }

      return DictionaryEntry(
        word: word,
        phonetic: phonetic,
        meanings: [
          Meaning(
            partOfSpeech: '释义',
            definitions: defs,
            examples: [],
          ),
        ],
      );
    } catch (e) {
      return null;
    }
  }
}
