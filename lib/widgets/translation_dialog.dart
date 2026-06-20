import 'package:flutter/material.dart';
import '../services/translation_service.dart';
import '../services/storage_service.dart';

class TranslationDialog extends StatefulWidget {
  final String text;

  const TranslationDialog({super.key, required this.text});

  @override
  State<TranslationDialog> createState() => _TranslationDialogState();
}

class _TranslationDialogState extends State<TranslationDialog> {
  final _storage = StorageService();
  String? _translation;
  bool _loading = true;
  String? _error;
  String _engineName = '翻译';

  // DeepSeek 分析
  String? _analysis;
  bool _analyzing = false;
  String? _analyzeError;
  bool _showAnalysis = false;

  @override
  void initState() {
    super.initState();
    _translate();
  }

  Future<void> _translate() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final engine = await _storage.getTranslationEngine();
    final apiKey = await _storage.getDeepSeekApiKey();

    final service = TranslationService();
    service.setEngine(engine);
    service.setDeepSeekApiKey(apiKey);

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

  Future<void> _analyzeWithDeepSeek() async {
    setState(() {
      _analyzing = true;
      _analyzeError = null;
      _showAnalysis = true;
    });

    final apiKey = await _storage.getDeepSeekApiKey();
    final service = TranslationService();
    service.setEngine(TranslationEngine.deepSeek);
    service.setDeepSeekApiKey(apiKey);

    final result = await service.analyzeSentence(widget.text);

    if (mounted) {
      setState(() {
        _analyzing = false;
        if (result.isError) {
          _analyzeError = result.error ?? '分析失败';
        } else {
          _analysis = result.translatedText;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 600, maxWidth: 420),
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
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                widget.text,
                style: const TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
            const SizedBox(height: 12),

            // DeepSeek 分析按钮
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _analyzing ? null : _analyzeWithDeepSeek,
                icon: const Icon(Icons.school, size: 18),
                label: Text(
                  _showAnalysis ? '正在分析中...' : 'DeepSeek 深度分析',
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

            // 翻译结果框
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8EC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF5D9A0)),
                ),
                child: _showAnalysis
                    ? _buildAnalysisView()
                    : _buildTranslationView(),
              ),
            ),
          ],
        ),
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
    if (_analyzing) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Column(
            children: [
              CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFE88D2E)),
              SizedBox(height: 10),
              Text('正在分析句子...', style: TextStyle(fontSize: 13, color: Colors.grey)),
            ],
          ),
        ),
      );
    }
    if (_analyzeError != null) {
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
    if (_analysis == null || _analysis!.isEmpty) {
      return const Center(child: Text('分析结果为空'));
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('📖 深度分析', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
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
          const SizedBox(height: 8),
          Text(
            _analysis!,
            style: const TextStyle(fontSize: 14, height: 1.7, color: Colors.black87),
          ),
        ],
      ),
    );
  }
}
