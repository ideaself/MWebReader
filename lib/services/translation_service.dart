import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/ai_supplier.dart';

enum TranslationEngine {
  myMemory,   // MyMemory (免费，无需 API Key)
  google,     // Google Translate
  deepSeek,   // AI API（DeepSeek 或自定义供应商）
}

class TranslationResult {
  final String translatedText;
  final String engine;
  final String? error;

  TranslationResult({
    required this.translatedText,
    required this.engine,
    this.error,
  });

  bool get isError => error != null;
}

class TranslationService {
  static const String myMemoryUrl = 'https://api.mymemory.translated.net/get';
  
  // Google Translate API (免费有限额)
  static const String googleTranslateUrl = 'https://translate.googleapis.com/translate_a/single';
  
  // DeepSeek API（兜底地址，正常情况下使用供应商自定义地址）
  static const String deepSeekUrl = 'https://api.deepseek.com/v1/chat/completions';
  static const String deepSeekModelsUrl = 'https://api.deepseek.com/v1/models';

  TranslationEngine _engine = TranslationEngine.myMemory;
  AISupplier? _supplier;

  TranslationEngine get engine => _engine;
  AISupplier? get supplier => _supplier;

  void setEngine(TranslationEngine engine) {
    _engine = engine;
  }

  void setSupplier(AISupplier? supplier) {
    _supplier = supplier;
  }

  String get _chatUrl => (_supplier != null && _supplier!.host.isNotEmpty)
      ? _supplier!.chatUrl
      : deepSeekUrl;

  String get _aiApiKey => _supplier?.apiKey ?? '';

  String get _aiModel => _supplier?.displayModel ?? 'deepseek-chat';

  String get _engineName => _supplier?.name.isNotEmpty == true ? _supplier!.name : 'AI';

  /// Fetch available models from AI 供应商 API
  Future<List<String>> fetchModels(AISupplier supplier) async {
    if (supplier.apiKey.isEmpty) {
      throw Exception('请先设置 API Key');
    }

    final response = await http.get(
      Uri.parse(supplier.host.isNotEmpty ? supplier.modelsUrl : deepSeekModelsUrl),
      headers: {
        'Authorization': 'Bearer ${supplier.apiKey}',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final models = data['data'] as List?;
      if (models != null) {
        return models
            .map((m) => m['id'] as String)
            .where((id) => id.isNotEmpty)
            .toList()
          ..sort();
      }
    } else {
      final errorData = jsonDecode(response.body) as Map<String, dynamic>;
      final error = errorData['error']?['message'] ?? '获取模型列表失败';
      throw Exception(error);
    }

    return [];
  }

  Future<TranslationResult> translate(String text, {
    String from = 'en',
    String to = 'zh-CN',
  }) async {
    if (text.trim().isEmpty) {
      return TranslationResult(
        translatedText: '',
        engine: _engine.name,
      );
    }

    switch (_engine) {
      case TranslationEngine.myMemory:
        return _translateMyMemory(text, from, to);
      case TranslationEngine.google:
        return _translateGoogle(text, from, to);
      case TranslationEngine.deepSeek:
        return _translateDeepSeek(text, from, to);
    }
  }

  /// MyMemory 翻译 (免费，无需 API Key)
  Future<TranslationResult> _translateMyMemory(String text, String from, String to) async {
    try {
      final uri = Uri.parse(myMemoryUrl).replace(queryParameters: {
        'q': text,
        'langpair': '$from|$to',
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final responseData = data['responseData'];
        if (responseData != null) {
          final translated = responseData['translatedText'];
          if (translated != null) {
            return TranslationResult(
              translatedText: translated as String,
              engine: 'MyMemory',
            );
          }
        }
      }
      return TranslationResult(
        translatedText: '',
        engine: 'MyMemory',
        error: '翻译失败',
      );
    } catch (e) {
      return TranslationResult(
        translatedText: '',
        engine: 'MyMemory',
        error: '网络错误',
      );
    }
  }

  /// Google Translate API
  Future<TranslationResult> _translateGoogle(String text, String from, String to) async {
    try {
      // Google Translate API 参数
      final langMap = {
        'en': 'en',
        'zh-CN': 'zh-CN',
        'zh': 'zh-CN',
        'ja': 'ja',
        'ko': 'ko',
        'fr': 'fr',
        'de': 'de',
        'es': 'es',
      };
      final fromLang = langMap[from] ?? 'en';
      final toLang = langMap[to] ?? 'zh-CN';

      final uri = Uri.parse(googleTranslateUrl).replace(queryParameters: {
        'client': 'gtx',
        'sl': fromLang,
        'tl': toLang,
        'dt': 't',
        'q': text,
      });

      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List && data.isNotEmpty) {
          final translations = data[0] as List;
          final translated = translations
              .map((t) => t[0] as String)
              .join('');
          return TranslationResult(
            translatedText: translated,
            engine: 'Google',
          );
        }
      }
      return TranslationResult(
        translatedText: '',
        engine: 'Google',
        error: '翻译失败',
      );
    } catch (e) {
      return TranslationResult(
        translatedText: '',
        engine: 'Google',
        error: '网络错误: $e',
      );
    }
  }

  /// AI API 翻译
  Future<TranslationResult> _translateDeepSeek(String text, String from, String to) async {
    if (_aiApiKey.isEmpty) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '请先设置 AI API Key',
      );
    }

    try {
      final langNames = {
        'en': 'English',
        'zh-CN': '简体中文',
        'zh': '中文',
        'ja': '日语',
        'ko': '韩语',
        'fr': '法语',
        'de': '德语',
        'es': '西班牙语',
      };
      final fromLang = langNames[from] ?? 'English';
      final toLang = langNames[to] ?? '简体中文';

      final prompt = '''请翻译以下文本从 $fromLang 到 $toLang。只返回翻译结果，不要添加任何解释或额外内容。

原文: $text

翻译:''';

      final response = await http.post(
        Uri.parse(_chatUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_aiApiKey',
        },
        body: jsonEncode({
          'model': _aiModel,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0.3,
          'max_tokens': 2000,
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final message = choices[0]['message'] as Map<String, dynamic>?;
          if (message != null) {
            final translated = message['content'] as String? ?? '';
            return TranslationResult(
              translatedText: translated.trim(),
              engine: _engineName,
            );
          }
        }
      } else {
        final errorData = jsonDecode(response.body) as Map<String, dynamic>;
        final error = errorData['error']?['message'] ?? 'API 错误';
        return TranslationResult(
          translatedText: '',
          engine: _engineName,
          error: error,
        );
      }

      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '翻译失败',
      );
    } catch (e) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '网络错误: $e',
      );
    }
  }

  /// AI 深度分析句子 - 语法/词汇/翻译等
  Future<TranslationResult> analyzeSentence(String text, {String from = 'en', String to = 'zh-CN'}) async {
    if (_aiApiKey.isEmpty) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '请先在设置中填写 AI API Key',
      );
    }

    try {
      final prompt = '''请对以下英文句子进行深度分析，用中文输出。按照下列格式：

【中文翻译】
整句的自然中文翻译

【语法分析】
- 句子结构：（例如：主句 + 宾语从句 / 简单句）
- 时态/语态：
- 重要语法点：

【重点词汇】
- 单词1 (词性)：中文释义 + 用法说明
- 单词2 (词性)：中文释义 + 用法说明
...（列出句中较难/重要的单词，5-8个）

【惯用表达/短语】
- 短语1：释义 + 例句
- 短语2：释义 + 例句
...

句子：$text
''';

      final response = await http.post(
        Uri.parse(_chatUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_aiApiKey',
        },
        body: jsonEncode({
          'model': _aiModel,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0.6,
          'max_tokens': 3000,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final message = choices[0]['message'] as Map<String, dynamic>?;
          if (message != null) {
            final content = message['content'] as String? ?? '';
            return TranslationResult(
              translatedText: content.trim(),
              engine: '$_engineName 深度分析',
            );
          }
        }
      } else {
        final errorData = jsonDecode(response.body) as Map<String, dynamic>;
        final error = errorData['error']?['message'] ?? 'API 错误';
        return TranslationResult(
          translatedText: '',
          engine: _engineName,
          error: error,
        );
      }

      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '分析失败',
      );
    } catch (e) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '网络错误: $e',
      );
    }
  }

  /// AI 使用自定义提示词分析
  Future<TranslationResult> analyzeWithCustomPrompt(String text, String prompt) async {
    if (_aiApiKey.isEmpty) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '请先在设置中填写 AI API Key',
      );
    }

    try {
      final response = await http.post(
        Uri.parse(_chatUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_aiApiKey',
        },
        body: jsonEncode({
          'model': _aiModel,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'temperature': 0.6,
          'max_tokens': 3000,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final message = choices[0]['message'] as Map<String, dynamic>?;
          if (message != null) {
            final content = message['content'] as String? ?? '';
            return TranslationResult(
              translatedText: content.trim(),
              engine: '$_engineName AI',
            );
          }
        }
      } else {
        final errorData = jsonDecode(response.body) as Map<String, dynamic>;
        final error = errorData['error']?['message'] ?? 'API 错误';
        return TranslationResult(
          translatedText: '',
          engine: _engineName,
          error: error,
        );
      }

      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '分析失败',
      );
    } catch (e) {
      return TranslationResult(
        translatedText: '',
        engine: _engineName,
        error: '网络错误: $e',
      );
    }
  }

  /// AI 流式分析
  Stream<String> analyzeWithCustomPromptStream(String text, String prompt) async* {
    if (_aiApiKey.isEmpty) {
      yield '错误：请先在设置中填写 AI API Key';
      return;
    }

    try {
      final request = http.Request('POST', Uri.parse(_chatUrl));
      request.headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $_aiApiKey',
      });
      request.body = jsonEncode({
        'model': _aiModel,
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
        'temperature': 0.6,
        'max_tokens': 3000,
        'stream': true,
      });

      final response = await http.Client().send(request).timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          throw TimeoutException('请求超时');
        },
      );

      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        final errorData = jsonDecode(body) as Map<String, dynamic>;
        final error = errorData['error']?['message'] ?? 'API 错误';
        yield '错误：$error';
        return;
      }

      String buffer = '';
      await for (final chunk in response.stream.transform(utf8.decoder)) {
        buffer += chunk;
        // 处理 SSE 格式
        final lines = buffer.split('\n');
        buffer = lines.removeLast(); // 保留不完整的行

        for (final line in lines) {
          if (line.startsWith('data: ')) {
            final data = line.substring(6).trim();
            if (data == '[DONE]') return;

            try {
              final json = jsonDecode(data) as Map<String, dynamic>;
              final choices = json['choices'] as List?;
              if (choices != null && choices.isNotEmpty) {
                final delta = choices[0]['delta'] as Map<String, dynamic>?;
                if (delta != null) {
                  final content = delta['content'] as String?;
                  if (content != null) {
                    yield content;
                  }
                }
              }
            } catch (_) {
              // 忽略解析错误
            }
          }
        }
      }
    } catch (e) {
      yield '\n\n错误：网络错误: $e';
    }
  }
}
