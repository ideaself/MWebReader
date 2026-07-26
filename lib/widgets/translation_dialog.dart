import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/translation_service.dart';
import '../services/storage_service.dart';

// AI 分析类型
enum AIAnalysisType {
  grammar,      // 语法分析
  vocabulary,   // 词汇分析
  translation,  // 翻译
  summary,      // 摘要
  context,      // 上下文理解
  simplify,     // 简化
  expand,       // 扩展
  custom,       // 自定义
}

class TranslationDialog extends StatefulWidget {
  final String text;
  final String? contextText;

  const TranslationDialog({super.key, required this.text, this.contextText});

  @override
  State<TranslationDialog> createState() => _TranslationDialogState();
}

class ChatMessage {
  final String role; // 'user' or 'assistant'
  final String content;

  ChatMessage({required this.role, required this.content});
}

class _TranslationDialogState extends State<TranslationDialog> {
  final _storage = StorageService();
  final _chatInputController = TextEditingController();
  final _chatScrollController = ScrollController();
  String? _translation;
  bool _loading = true;
  String? _error;
  String _engineName = '翻译';

  // AI 分析
  String _analysis = '';
  bool _analyzing = false;
  String? _analyzeError;
  bool _showAnalysis = false;
  AIAnalysisType _currentAnalysisType = AIAnalysisType.grammar;
  StreamSubscription<String>? _analysisSubscription;

  // 多轮对话
  final List<ChatMessage> _chatHistory = [];
  String _currentStreamingMessage = '';
  bool _showChat = false;

  // 自定义提示词
  final _customPromptController = TextEditingController();
  String _customPrompt = '';

  // 预设提示词
  static const Map<AIAnalysisType, String> _presetPrompts = {
    AIAnalysisType.grammar: '''请对以下英文句子进行语法分析，用中文输出：

【句子结构】
- 主句/从句划分
- 主语/谓语/宾语标注

【时态语态】
- 使用的时态和语态

【语法重点】
- 值得注意的语法点
- 常见错误提醒

【学习建议】
- 如何记忆这个语法结构

句子：''',
    AIAnalysisType.vocabulary: '''请分析以下句子中的重点词汇，用中文输出：

【词汇列表】
对句中5-8个较难或重要的单词，提供：
- 单词 (词性)：音标、中文释义、常用搭配

【词根词缀】
- 相关词根词缀分析

【记忆技巧】
- 联想记忆方法

【同义词/反义词】
- 相关词汇拓展

句子：''',
    AIAnalysisType.translation: '''请翻译以下英文句子，用中文输出：

【翻译】
自然流畅的中文翻译

【翻译技巧】
- 使用了哪些翻译技巧（意译、直译、增译等）

【文化背景】
- 相关文化背景知识（如有）

【同义表达】
- 其他可能的翻译方式

句子：''',
    AIAnalysisType.summary: '''请用中文简要总结以下句子的核心意思（1-2句话）：

句子：''',
    AIAnalysisType.context: '''请分析以下句子在上下文中的作用和含义，用中文输出：

【句子功能】
- 这句话在段落/文章中的作用（引入、过渡、总结、论证等）

【逻辑关系】
- 与前文的逻辑关系
- 与后文的预期衔接

【深层含义】
- 作者想要传达的核心信息
- 可能的言外之意

【学习要点】
- 这类句子在英语写作/阅读中的常见用法

句子：''',
    AIAnalysisType.simplify: '''请用更简单易懂的英文改写以下句子，适合英语初学者理解：

原句：''',
    AIAnalysisType.expand: '''请扩展以下句子，增加更多细节和描述，用英文输出：

原句：''',
    AIAnalysisType.custom: '', // 自定义提示词
  };

  @override
  void initState() {
    super.initState();
    _translate();
    _loadCustomPrompt();
  }

  @override
  void dispose() {
    _analysisSubscription?.cancel();
    _customPromptController.dispose();
    _chatInputController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomPrompt() async {
    final saved = await _storage.getCustomAIPrompt();
    if (saved != null && saved.isNotEmpty) {
      _customPromptController.text = saved;
      _customPrompt = saved;
    }
  }

  Future<void> _saveCustomPrompt(String prompt) async {
    await _storage.saveCustomAIPrompt(prompt);
    _customPrompt = prompt;
  }

  Future<void> _translate() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final engine = await _storage.getTranslationEngine();
    final apiKey = await _storage.getDeepSeekApiKey();
    final model = await _storage.getDeepSeekModel();

    final service = TranslationService();
    service.setEngine(engine);
    service.setDeepSeekApiKey(apiKey);
    if (model != null) service.setDeepSeekModel(model);

    final result = await service.translate(widget.text);
    _engineName = result.engine;

    if (mounted) {
      setState(() {
        _loading = false;
        if (result.isError) {
          _error = result.error ?? '翻译失败';
        } else {
          _translation = result.translatedText;
        }
      });
    }
  }

  void _analyzeWithAI() {
    // 取消之前的订阅
    _analysisSubscription?.cancel();

    setState(() {
      _analyzing = true;
      _analyzeError = null;
      _showAnalysis = true;
      _analysis = '';
    });

    final apiKey = _storage.getDeepSeekApiKey();
    final model = _storage.getDeepSeekModel();
    Future.wait([apiKey, model]).then((results) {
      final key = results[0] as String?;
      final modelValue = results[1] as String?;
      final service = TranslationService();
      service.setEngine(TranslationEngine.deepSeek);
      service.setDeepSeekApiKey(key);
      if (modelValue != null) service.setDeepSeekModel(modelValue);

      String prompt;
      if (_currentAnalysisType == AIAnalysisType.custom) {
        prompt = '$_customPrompt\n\n${widget.text}';
      } else if (_currentAnalysisType == AIAnalysisType.context && widget.contextText != null) {
        prompt = '${_presetPrompts[_currentAnalysisType]}\n${widget.text}\n\n原文上下文：\n${widget.contextText}';
      } else {
        prompt = '${_presetPrompts[_currentAnalysisType]}\n${widget.text}';
      }

      final stream = service.analyzeWithCustomPromptStream(widget.text, prompt);

      _analysisSubscription = stream.listen(
        (chunk) {
          if (mounted) {
            setState(() {
              _analysis += chunk;
              _analyzing = false;
            });
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() {
              _analyzing = false;
              _analyzeError = error.toString();
            });
          }
        },
        onDone: () {
          if (mounted) {
            setState(() {
              _analyzing = false;
            });
          }
        },
      );
    });
  }

  void _sendMessage(String question) {
    if (question.trim().isEmpty || _analyzing) return;

    final userMessage = ChatMessage(role: 'user', content: question);
    setState(() {
      _chatHistory.add(userMessage);
      _currentStreamingMessage = '';
      _analyzing = true;
    });

    _chatInputController.clear();

    // 构建包含对话历史的提示词
    final apiKey = _storage.getDeepSeekApiKey();
    final model = _storage.getDeepSeekModel();
    Future.wait([apiKey, model]).then((results) {
      final key = results[0] as String?;
      final modelValue = results[1] as String?;
      final service = TranslationService();
      service.setEngine(TranslationEngine.deepSeek);
      service.setDeepSeekApiKey(key);
      if (modelValue != null) service.setDeepSeekModel(modelValue);

      // 构建多轮对话提示词
      final buffer = StringBuffer();
      buffer.writeln('你是一个英语学习助手，帮助用户理解英语句子。');
      buffer.writeln('当前句子：${widget.text}');
      if (widget.contextText != null) {
        buffer.writeln('');
        buffer.writeln('原文上下文：');
        buffer.writeln(widget.contextText);
      }
      buffer.writeln('');
      buffer.writeln('对话历史：');

      // 添加之前的对话（最多保留最近5轮）
      final recentHistory = _chatHistory.length > 10
          ? _chatHistory.sublist(_chatHistory.length - 10)
          : _chatHistory;

      for (final msg in recentHistory) {
        if (msg.role == 'user') {
          buffer.writeln('用户：${msg.content}');
        } else {
          buffer.writeln('助手：${msg.content}');
        }
      }

      buffer.writeln('');
      buffer.writeln('请根据以上对话历史和当前句子，回答用户的最新问题。');

      final prompt = buffer.toString();
      final stream = service.analyzeWithCustomPromptStream(widget.text, prompt);

      _analysisSubscription?.cancel();
      _analysisSubscription = stream.listen(
        (chunk) {
          if (mounted) {
            setState(() {
              _currentStreamingMessage += chunk;
            });
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() {
              _analyzing = false;
              _currentStreamingMessage = '错误：$error';
              _chatHistory.add(ChatMessage(role: 'assistant', content: _currentStreamingMessage));
              _currentStreamingMessage = '';
            });
          }
        },
        onDone: () {
          if (mounted && _currentStreamingMessage.isNotEmpty) {
            setState(() {
              _chatHistory.add(ChatMessage(role: 'assistant', content: _currentStreamingMessage));
              _currentStreamingMessage = '';
              _analyzing = false;
            });
          }
        },
      );
    });
  }

  void _showCustomPromptDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑自定义提示词'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: TextField(
            controller: _customPromptController,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            decoration: const InputDecoration(
              hintText: '在此输入你的提示词...\n\n例如：请解释以下句子的含义...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () {
              _saveCustomPrompt(_customPromptController.text);
              Navigator.of(ctx).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 650, maxWidth: 420),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.translate, color: Color(0xFFE88D2E), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '翻译',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '引擎: $_engineName',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // 原文区域
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 120),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: SingleChildScrollView(
                child: Text(
                  widget.text,
                  style: const TextStyle(fontSize: 15, height: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // AI 分析选项
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildAnalysisChip('语法', AIAnalysisType.grammar),
                _buildAnalysisChip('词汇', AIAnalysisType.vocabulary),
                _buildAnalysisChip('翻译', AIAnalysisType.translation),
                _buildAnalysisChip('摘要', AIAnalysisType.summary),
                _buildAnalysisChip('上下文', AIAnalysisType.context),
                _buildAnalysisChip('简化', AIAnalysisType.simplify),
                _buildAnalysisChip('扩展', AIAnalysisType.expand),
                _buildCustomPromptChip(),
              ],
            ),
            const SizedBox(height: 10),

            // AI 分析按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _analyzing ? null : _analyzeWithAI,
                icon: _analyzing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(
                  _analyzing ? '分析中...' : 'AI 分析',
                  style: const TextStyle(fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE88D2E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 结果区域
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8EC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF5D9A0)),
                ),
                child: _showChat
                    ? _buildChatView()
                    : (_showAnalysis ? _buildAnalysisView() : _buildTranslationView()),
              ),
            ),

            // 对话输入框
            if (_showChat) ...[
              const SizedBox(height: 10),
              _buildChatInput(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAnalysisChip(String label, AIAnalysisType type) {
    final isSelected = _currentAnalysisType == type;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: isSelected,
        onSelected: (selected) {
          setState(() => _currentAnalysisType = type);
        },
        selectedColor: const Color(0xFFE88D2E),
        backgroundColor: Colors.grey.shade100,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : Colors.black87,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildCustomPromptChip() {
    final isSelected = _currentAnalysisType == AIAnalysisType.custom;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(
          Icons.edit,
          size: 16,
          color: isSelected ? Colors.white : Colors.orange,
        ),
        label: const Text('自定义', style: TextStyle(fontSize: 12)),
        onPressed: () {
          setState(() => _currentAnalysisType = AIAnalysisType.custom);
          _showCustomPromptDialog();
        },
        backgroundColor: isSelected ? const Color(0xFFE88D2E) : Colors.grey.shade100,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : Colors.black87,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildTranslationView() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 32),
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 14)),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      child: Text(
        _translation ?? '',
        style: const TextStyle(fontSize: 15, height: 1.6, color: Colors.black87),
      ),
    );
  }

  Widget _buildAnalysisView() {
    if (_analyzing && _analysis.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Column(
            children: [
              CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE88D2E)),
              SizedBox(height: 10),
              Text('正在分析...', style: TextStyle(fontSize: 13, color: Colors.grey)),
            ],
          ),
        ),
      );
    }
    if (_analyzeError != null && _analysis.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 32),
            const SizedBox(height: 8),
            Text(_analyzeError!, style: const TextStyle(color: Colors.red, fontSize: 14), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                setState(() => _showAnalysis = false);
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFE88D2E),
              ),
              child: const Text('返回翻译'),
            ),
          ],
        ),
      );
    }
    if (_analysis.isEmpty && !_analyzing) {
      return const Center(child: Text('分析结果为空'));
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _getAnalysisTypeLabel(),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Row(
                children: [
                  if (_analyzing)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE88D2E)),
                    ),
                  if (_analysis.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _analysis));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制'), duration: Duration(seconds: 1)),
                        );
                      },
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: '复制',
                    ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() => _showAnalysis = false),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: const Color(0xFFE88D2E),
                    ),
                    child: const Text('查看翻译', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _analysis,
            style: const TextStyle(fontSize: 14, height: 1.7, color: Colors.black87),
          ),
          if (_analyzing)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                '●',
                style: TextStyle(color: Color(0xFFE88D2E)),
              ),
            ),
          if (!_analyzing && _analysis.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _showChat = true;
                    // 添加初始分析结果到对话历史
                    _chatHistory.clear();
                    _chatHistory.add(ChatMessage(role: 'assistant', content: _analysis));
                  });
                },
                icon: const Icon(Icons.chat_bubble_outline, size: 16),
                label: const Text('继续对话', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE88D2E),
                  side: const BorderSide(color: Color(0xFFE88D2E)),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChatView() {
    return Column(
      children: [
        // 对话历史
        Expanded(
          child: ListView.builder(
            controller: _chatScrollController,
            itemCount: _chatHistory.length + (_currentStreamingMessage.isNotEmpty ? 1 : 0),
            itemBuilder: (context, index) {
              if (index < _chatHistory.length) {
                final msg = _chatHistory[index];
                return _buildChatBubble(msg);
              } else {
                // 正在流式输出的消息
                return _buildChatBubble(ChatMessage(role: 'assistant', content: _currentStreamingMessage));
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildChatBubble(ChatMessage msg) {
    final isUser = msg.role == 'user';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            const CircleAvatar(
              radius: 14,
              backgroundColor: Color(0xFFE88D2E),
              child: Icon(Icons.auto_awesome, size: 14, color: Colors.white),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isUser ? const Color(0xFFE88D2E) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: isUser ? null : Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                msg.content,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: isUser ? Colors.white : Colors.black87,
                ),
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            const CircleAvatar(
              radius: 14,
              backgroundColor: Colors.blue,
              child: Icon(Icons.person, size: 14, color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChatInput() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: () {
              setState(() {
                _showChat = false;
                _chatHistory.clear();
              });
            },
            tooltip: '关闭对话',
          ),
          Expanded(
            child: TextField(
              controller: _chatInputController,
              decoration: const InputDecoration(
                hintText: '继续提问...',
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
              ),
              onSubmitted: _sendMessage,
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.send,
              size: 20,
              color: _analyzing ? Colors.grey : const Color(0xFFE88D2E),
            ),
            onPressed: _analyzing ? null : () => _sendMessage(_chatInputController.text),
          ),
        ],
      ),
    );
  }

  String _getAnalysisTypeLabel() {
    switch (_currentAnalysisType) {
      case AIAnalysisType.grammar:
        return '📖 语法分析';
      case AIAnalysisType.vocabulary:
        return '📚 词汇分析';
      case AIAnalysisType.translation:
        return '🔄 翻译解析';
      case AIAnalysisType.summary:
        return '📝 摘要';
      case AIAnalysisType.context:
        return '🔍 上下文理解';
      case AIAnalysisType.simplify:
        return '✏️ 简化改写';
      case AIAnalysisType.expand:
        return '📝 扩展改写';
      case AIAnalysisType.custom:
        return '🤖 自定义分析';
    }
  }
}
