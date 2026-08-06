import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../models/bookmark.dart';
import '../models/ai_supplier.dart';
import '../models/dictionary.dart';
import '../models/history_item.dart';
import '../models/vocabulary_item.dart';
import '../services/storage_service.dart';
import '../services/mdx_dictionary_service.dart';
import '../services/dictionary_service.dart';
import '../services/translation_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _storage = StorageService();
  final _mdxService = MdxDictionaryService();
  List<LocalDictionary> _dictionaries = [];
  String? _defaultDictId;
  bool _useLocalDict = false;
  
  // Dictionary source
  DictionarySource _dictSource = DictionarySource.freeDictionary;
  
  // Translation engine
  TranslationEngine _transEngine = TranslationEngine.myMemory;
  List<AISupplier> _suppliers = [];
  String? _activeSupplierId;
  final _supplierKeyController = TextEditingController();
  final _supplierHostController = TextEditingController();
  String _supplierProtocol = 'https';
  String _supplierModel = '';
  List<String> _supplierModels = [];
  bool _isLoadingModels = false;
  
  // Dark mode
  bool _darkMode = false;
  
  // Vocabulary count for stats
  int _vocabularyCount = 0;
  
  // Reading stats
  Map<String, dynamic> _readingStats = {};
  
  // Desktop mode sites
  List<String> _desktopModeSites = [];

  // App version
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = 'v${info.version}');
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _supplierKeyController.dispose();
    _supplierHostController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final dicts = await _storage.getDictionaries();
      final defaultId = await _storage.getDefaultDictionaryId();
      final useLocal = await _storage.getUseLocalDictionary();
      final dictSource = await _storage.getDictionarySource();
      final transEngine = await _storage.getTranslationEngine();
      final suppliers = await _storage.getAISuppliers();
      final activeSupplier = await _storage.getActiveSupplier();
      final darkMode = await _storage.getDarkMode();
      final vocabulary = await _storage.getVocabulary();
      final stats = await _storage.getReadingStats();
      final desktopSites = await _storage.getDesktopModeSites();
      
      if (mounted) {
        setState(() {
          _dictionaries = dicts;
          _defaultDictId = defaultId;
          _useLocalDict = useLocal;
          _dictSource = dictSource;
          _transEngine = transEngine;
          _suppliers = suppliers;
          _activeSupplierId = activeSupplier?.id;
          _supplierKeyController.text = activeSupplier?.apiKey ?? '';
          _supplierHostController.text = activeSupplier?.host ?? '';
          _supplierProtocol = activeSupplier?.protocol ?? 'https';
          _supplierModel = activeSupplier?.model ?? '';
          _supplierModels = activeSupplier?.models ?? [];
          _darkMode = darkMode;
          _vocabularyCount = vocabulary.length;
          _readingStats = stats;
          _desktopModeSites = desktopSites;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _addDictionary() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty) return;

      // Find MDX file
      String? mdxPath;
      String? mddPath;
      String? cssPath;

      for (final file in result.files) {
        if (file.path == null) continue;
        final path = file.path!.toLowerCase();
        if (path.endsWith('.mdx')) {
          mdxPath = file.path!;
        } else if (path.endsWith('.mdd')) {
          mddPath = file.path!;
        } else if (path.endsWith('.css')) {
          cssPath = file.path!;
        }
      }

      // If only one file selected and it's MDX, auto-detect MDD and CSS
      if (mdxPath != null && mddPath == null) {
        final autoMdd = mdxPath.replaceAll('.mdx', '.mdd').replaceAll('.MDX', '.MDD');
        if (await File(autoMdd).exists()) {
          mddPath = autoMdd;
        }
      }
      if (mdxPath != null && cssPath == null) {
        final baseName = mdxPath.replaceAll(RegExp(r'\.mdx$', caseSensitive: false), '');
        final autoCss = '$baseName.css';
        if (await File(autoCss).exists()) {
          cssPath = autoCss;
        }
      }

      if (mdxPath == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('请选择 .mdx 格式的词典文件')),
          );
        }
        return;
      }

      // Copy to app directory
      final appDir = await getApplicationDocumentsDirectory();
      final dictDir = Directory('${appDir.path}/dictionaries');
      if (!await dictDir.exists()) {
        await dictDir.create(recursive: true);
      }

      final mdxFileName = mdxPath.split('/').last;
      final mdxDestPath = '${dictDir.path}/$mdxFileName';
      await File(mdxPath).copy(mdxDestPath);

      String? mddDestPath;
      if (mddPath != null) {
        final mddFileName = mddPath.split('/').last;
        mddDestPath = '${dictDir.path}/$mddFileName';
        await File(mddPath).copy(mddDestPath);
      }

      String? cssDestPath;
      if (cssPath != null) {
        final cssFileName = cssPath.split('/').last;
        cssDestPath = '${dictDir.path}/$cssFileName';
        await File(cssPath).copy(cssDestPath);
      }

      final dict = LocalDictionary(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: mdxFileName.replaceAll('.mdx', '').replaceAll('.MDX', ''),
        filePath: mdxDestPath,
        mddPath: mddDestPath,
        cssPath: cssDestPath,
        addedAt: DateTime.now(),
      );

      await _storage.addDictionary(dict);

      // If first dictionary, set as default
      if (_dictionaries.isEmpty) {
        await _storage.setDefaultDictionaryId(dict.id);
        await _storage.setUseLocalDictionary(true);
      }

      await _loadSettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('词典添加成功')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('添加失败: $e')),
        );
      }
    }
  }

  Future<void> _removeDictionary(LocalDictionary dict) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除词典'),
        content: Text('确定删除「${dict.name}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      await _mdxService.closeDictionary(dict.id);
      await _storage.removeDictionary(dict.id);

      // Delete files
      try {
        await File(dict.filePath).delete();
        if (dict.mddPath != null) {
          await File(dict.mddPath!).delete();
        }
      } catch (_) {}

      await _loadSettings();
    }
  }

  Future<void> _setDefaultDictionary(String? id) async {
    await _storage.setDefaultDictionaryId(id);
    if (id != null) {
      await _storage.setUseLocalDictionary(true);
    }
    await _loadSettings();
  }

  Future<void> _toggleUseLocal(bool value) async {
    await _storage.setUseLocalDictionary(value);
    await _loadSettings();
  }

  Future<void> _setDictionarySource(DictionarySource source) async {
    await _storage.setDictionarySource(source);
    setState(() {
      _dictSource = source;
    });
  }

  Future<void> _setTranslationEngine(TranslationEngine engine) async {
    await _storage.setTranslationEngine(engine);
    setState(() {
      _transEngine = engine;
    });
  }

  AISupplier? get _currentSupplier {
    if (_activeSupplierId == null) return null;
    for (final s in _suppliers) {
      if (s.id == _activeSupplierId) return s;
    }
    return null;
  }

  void _applySupplierToForm(AISupplier? s) {
    _supplierKeyController.text = s?.apiKey ?? '';
    _supplierHostController.text = s?.host ?? '';
    _supplierProtocol = s?.protocol ?? 'https';
    _supplierModel = s?.model ?? '';
    _supplierModels = s?.models ?? [];
  }

  Future<void> _saveSuppliers() async {
    await _storage.saveAISuppliers(_suppliers);
    await _storage.setActiveSupplierId(_activeSupplierId);
  }

  Future<void> _selectSupplier(AISupplier s) async {
    setState(() {
      _activeSupplierId = s.id;
    });
    _applySupplierToForm(s);
    await _saveSuppliers();
  }

  Future<void> _showSupplierDialog({AISupplier? existing}) async {
    final isEdit = existing != null;
    final nameController = TextEditingController(text: existing?.name ?? '');
    final hostController = TextEditingController(text: existing?.host ?? '');
    String protocol = existing?.protocol ?? 'https';

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(isEdit ? '编辑供应商' : '新增供应商'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: '供应商名称',
                  hintText: '如：DeepSeek / Kimi / 自定义网关',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  DropdownButton<String>(
                    value: protocol,
                    items: const [
                      DropdownMenuItem(value: 'https', child: Text('https')),
                      DropdownMenuItem(value: 'http', child: Text('http')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => protocol = v);
                    },
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: hostController,
                      decoration: const InputDecoration(
                        labelText: 'API 地址',
                        hintText: '如 api.deepseek.com/v1',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                final name = nameController.text.trim();
                final host = hostController.text.trim().replaceAll(RegExp(r'^https?://'), '');
                if (name.isEmpty || host.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('请填写供应商名称和 API 地址')),
                  );
                  return;
                }
                Navigator.of(ctx).pop({'name': name, 'host': host, 'protocol': protocol});
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );

    if (result == null) return;

    if (isEdit) {
      final s = _currentSupplier;
      if (s == null) return;
      s.name = result['name'] as String;
      s.protocol = result['protocol'] as String;
      s.host = result['host'] as String;
      _applySupplierToForm(s);
    } else {
      final s = AISupplier(
        id: 'sup_${DateTime.now().millisecondsSinceEpoch}',
        name: result['name'] as String,
        protocol: result['protocol'] as String,
        host: result['host'] as String,
      );
      _suppliers.add(s);
      _activeSupplierId = s.id;
      _applySupplierToForm(s);
    }
    await _saveSuppliers();
    if (mounted) setState(() {});
  }

  Future<void> _deleteSupplier() async {
    final s = _currentSupplier;
    if (s == null || s.isDefault) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除供应商'),
        content: Text('确定删除供应商「${s.name}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    _suppliers.removeWhere((x) => x.id == s.id);
    if (_activeSupplierId == s.id) {
      final fallback = _suppliers.firstWhere((x) => x.isDefault, orElse: () => _suppliers.first);
      _activeSupplierId = fallback.id;
      _applySupplierToForm(fallback);
    }
    await _saveSuppliers();
    if (mounted) setState(() {});
  }

  Future<void> _saveSupplier() async {
    final s = _currentSupplier;
    if (s == null) return;
    s.protocol = _supplierProtocol;
    s.host = _supplierHostController.text.trim().replaceAll(RegExp(r'^https?://'), '');
    s.apiKey = _supplierKeyController.text.trim();
    await _saveSuppliers();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('供应商设置已保存')),
      );
    }
  }

  Future<void> _fetchSupplierModels() async {
    final s = _currentSupplier;
    if (s == null) return;
    if (_supplierKeyController.text.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先输入 API Key')),
        );
      }
      return;
    }

    setState(() {
      _isLoadingModels = true;
    });

    try {
      final test = AISupplier(
        id: s.id,
        name: s.name,
        protocol: _supplierProtocol,
        host: _supplierHostController.text.trim().replaceAll(RegExp(r'^https?://'), ''),
        apiKey: _supplierKeyController.text.trim(),
      );
      final translationService = TranslationService();
      final models = await translationService.fetchModels(test);

      if (mounted) {
        setState(() {
          // 同步写回，确保模型获取成功时配置一并生效（无需再点保存）
          s.protocol = test.protocol;
          s.host = test.host;
          s.apiKey = test.apiKey;
          s.models = models;
          _supplierProtocol = test.protocol;
          _supplierModels = models;
          // 未选过模型时自动选中第一个，避免请求落到默认 deepseek-chat
          if (_supplierModel.isEmpty && models.isNotEmpty) {
            s.model = models.first;
            _supplierModel = models.first;
          }
          _isLoadingModels = false;
        });
        await _saveSuppliers();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('获取到 ${models.length} 个模型')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingModels = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取失败: $e')),
        );
      }
    }
  }

  Future<void> _selectSupplierModel(String model) async {
    final s = _currentSupplier;
    if (s == null) return;
    s.model = model;
    _supplierModel = model;
    await _saveSuppliers();
    if (mounted) setState(() {});
  }

  Future<void> _toggleDarkMode(bool value) async {
    await _storage.setDarkMode(value);
    setState(() {
      _darkMode = value;
    });
  }

  Future<void> _addDesktopModeSite() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('添加桌面端网站'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: '输入域名，如 www.zhihu.com',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('添加'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      final domain = controller.text.trim();
      if (domain.isNotEmpty && !_desktopModeSites.contains(domain)) {
        await _storage.addDesktopModeSite(domain);
        await _loadSettings();
      }
    }
  }

  Future<void> _removeDesktopModeSite(String domain) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除桌面端网站'),
        content: Text('确定删除「$domain」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      await _storage.removeDesktopModeSite(domain);
      await _loadSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _darkMode ? const Color(0xFF1A1A2E) : const Color(0xFFF9F9FB);
    final textColor = _darkMode ? Colors.white : Colors.black87;
    final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    
    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardColor,
        elevation: 1,
        scrolledUnderElevation: 1,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: textColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          '设置',
          style: TextStyle(color: textColor, fontSize: 17),
        ),
      ),
      body: ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                _buildSectionTitle('外观'),
                _buildDarkModeToggle(),
                const SizedBox(height: 24),
                _buildSectionTitle('桌面端网站'),
                _buildDesktopModeSites(),
                const SizedBox(height: 24),
                _buildSectionTitle('阅读统计'),
                _buildReadingStats(),
                const SizedBox(height: 24),
                _buildSectionTitle('数据备份'),
                _buildBackupSection(),
                const SizedBox(height: 24),
                _buildSectionTitle('词典设置'),
                _buildUseLocalToggle(),
                const SizedBox(height: 8),
                _buildDictionaryList(),
                const SizedBox(height: 16),
                _buildOnlineDictionarySource(),
                const SizedBox(height: 24),
                _buildSectionTitle('翻译设置'),
                _buildTranslationEngineSelector(),
                if (_transEngine == TranslationEngine.deepSeek) ...[
                  const SizedBox(height: 12),
                  _buildSupplierPanel(),
                ],
                const SizedBox(height: 24),
                _buildSectionTitle('关于'),
                _buildAboutTile(),
              ],
            ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.black54,
        ),
      ),
    );
  }

  Widget _buildDarkModeToggle() {
    final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SwitchListTile(
        title: const Text('夜间模式'),
        subtitle: const Text(
          '深色背景，护眼阅读',
          style: TextStyle(fontSize: 13, color: Colors.black54),
        ),
        value: _darkMode,
        onChanged: _toggleDarkMode,
        activeThumbColor: const Color(0xFF3457D5),
        secondary: Icon(
          _darkMode ? Icons.dark_mode : Icons.light_mode,
          color: _darkMode ? const Color(0xFFFFB74D) : Colors.grey,
        ),
      ),
    );
  }

  Widget _buildDesktopModeSites() {
    final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          if (_desktopModeSites.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(Icons.devices, size: 40, color: Colors.black26),
                  const SizedBox(height: 8),
                  const Text(
                    '暂无桌面端网站',
                    style: TextStyle(color: Colors.black45),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '添加的网站将自动以桌面模式加载',
                    style: TextStyle(color: Colors.black38, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ..._desktopModeSites.map((domain) => ListTile(
              leading: const Icon(Icons.language, color: Color(0xFF3457D5)),
              title: Text(domain),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: () => _removeDesktopModeSite(domain),
              ),
            )),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add, color: Color(0xFF3457D5)),
            title: const Text(
              '添加桌面端网站',
              style: TextStyle(color: Color(0xFF3457D5), fontWeight: FontWeight.w600),
            ),
            onTap: _addDesktopModeSite,
          ),
        ],
      ),
    );
  }

  Widget _buildReadingStats() {
    try {
      final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
      final textColor = _darkMode ? Colors.white : const Color(0xFF1A1A2E);
      final subtitleColor = _darkMode ? Colors.white54 : Colors.black54;
      
      final totalSeconds = _readingStats['totalSeconds'] ?? 0;
      final articles = _readingStats['articles'] ?? 0;
      
      final hours = totalSeconds is int ? totalSeconds ~/ 3600 : 0;
      final minutes = totalSeconds is int ? (totalSeconds % 3600) ~/ 60 : 0;
      final totalTime = hours > 0 ? '$hours小时$minutes分钟' : '$minutes分钟';
      
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final dailyStats = _readingStats['dailyStats'];
      final Map<String, dynamic> safeDailyStats = dailyStats is Map ? Map<String, dynamic>.from(dailyStats) : {};
      final todayData = safeDailyStats[today];
      final Map<String, dynamic> safeTodayData = todayData is Map ? Map<String, dynamic>.from(todayData) : {};
      final todayMinutes = ((safeTodayData['seconds'] ?? 0) as num).toInt() ~/ 60;
      
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatItem(Icons.article_outlined, '文章数', '$articles', textColor, subtitleColor),
              _buildStatItem(Icons.bookmark_outline, '生词数', '$_vocabularyCount', textColor, subtitleColor),
              _buildStatItem(Icons.timer_outlined, '今日', '$todayMinutes分钟', textColor, subtitleColor),
              GestureDetector(
                onTap: () => _showDailyChart(safeDailyStats),
                child: _buildStatItem(Icons.access_time, '总时长', totalTime, textColor, subtitleColor),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text('统计数据加载中...'),
      );
    }
  }

  void _showDailyChart(Map<String, dynamic> dailyStats) {
    final sortedKeys = dailyStats.keys.toList()..sort();
    if (sortedKeys.isEmpty) return;

    int page = (sortedKeys.length / 7).ceil() - 1;
    if (page < 0) page = 0;
    final totalPages = sortedKeys.isEmpty ? 1 : (sortedKeys.length / 7).ceil();
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black54;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final start = page * 7;
            final end = (start + 7).clamp(0, sortedKeys.length);
            final pageKeys = sortedKeys.sublist(start, end);

            final maxSeconds = pageKeys.fold<int>(0, (max, key) {
              final d = dailyStats[key];
              final s = d is Map ? ((d['seconds'] ?? 0) as num).toInt() : 0;
              return s > max ? s : max;
            });

            return Container(
              height: 320,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              decoration: BoxDecoration(
                color: _darkMode ? const Color(0xFF2A2A3E) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 16),
                ],
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '每日阅读时长',
                    style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600,
                      color: _darkMode ? Colors.white : const Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: pageKeys.isEmpty
                        ? const Center(child: Text('暂无数据'))
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: pageKeys.map((key) {
                              final d = dailyStats[key];
                              final s = d is Map ? ((d['seconds'] ?? 0) as num).toInt() : 0;
                              final m = s ~/ 60;
                              final ratio = maxSeconds > 0 ? s / maxSeconds : 0.0;
                              final label = key.substring(5);
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(
                                        '$m',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: subtitleColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        height: ratio * 160,
                                        constraints: const BoxConstraints(minHeight: 2),
                                        decoration: BoxDecoration(
                                          color: s > 0 ? const Color(0xFF3457D5) : Colors.grey.shade200,
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: subtitleColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                  const SizedBox(height: 12),
                  if (totalPages > 1)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left, size: 28),
                          onPressed: page > 0 ? () => setSheetState(() => page--) : null,
                        ),
                        Text(
                          '${page * 7 + 1}-$end / ${sortedKeys.length}',
                          style: TextStyle(fontSize: 13, color: subtitleColor),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right, size: 28),
                          onPressed: page < totalPages - 1 ? () => setSheetState(() => page++) : null,
                        ),
                      ],
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatItem(IconData icon, String label, String value, Color textColor, Color subtitleColor) {
    return Column(
      children: [
        Icon(icon, size: 24, color: const Color(0xFF3457D5)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: subtitleColor),
        ),
      ],
    );
  }

  Widget _buildBackupSection() {
    final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.upload_file, color: Color(0xFF3457D5)),
            title: const Text('导出数据'),
            subtitle: const Text(
              '导出收藏夹、历史记录、生词本为JSON文件',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            onTap: _exportData,
          ),
          Divider(height: 1, indent: 16, endIndent: 16, color: Colors.grey.shade200),
          ListTile(
            leading: const Icon(Icons.download, color: Color(0xFF3457D5)),
            title: const Text('导入数据'),
            subtitle: const Text(
              '从JSON文件恢复收藏夹、历史记录、生词本',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
            onTap: _importData,
          ),
        ],
      ),
    );
  }

  Future<void> _exportData() async {
    try {
      final bookmarks = await _storage.getBookmarks();
      final history = await _storage.getHistory(max: 1000);
      final vocabulary = await _storage.getVocabulary();
      
      final data = {
        'version': '1.0',
        'exportedAt': DateTime.now().toIso8601String(),
        'bookmarks': bookmarks.map((b) => b.toMap()).toList(),
        'history': history.map((h) => h.toMap()).toList(),
        'vocabulary': vocabulary.map((v) => v.toMap()).toList(),
      };
      
      final jsonStr = const JsonEncoder.withIndent('  ').convert(data);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'mwebreader_backup_$timestamp.json';
      
      // 保存到 Download 目录
      final downloadDir = Directory('/storage/emulated/0/Download');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }
      final file = File('${downloadDir.path}/$fileName');
      await file.writeAsString(jsonStr);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已保存到 Download/$fileName'),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: '分享',
              textColor: const Color(0xFF3457D5),
              onPressed: () => Share.shareXFiles([XFile(file.path)], text: 'MWebReader数据备份'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导出失败: $e'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _importData() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      
      if (result == null || result.files.isEmpty) return;
      
      final file = File(result.files.first.path!);
      final jsonStr = await file.readAsString();
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      
      // 导入收藏夹
      if (data['bookmarks'] != null) {
        final bookmarks = (data['bookmarks'] as List)
            .map((b) => Bookmark.fromMap(b as Map<String, dynamic>))
            .toList();
        await _storage.saveBookmarks(bookmarks);
      }
      
      // 导入历史记录
      if (data['history'] != null) {
        final history = (data['history'] as List)
            .map((h) => HistoryItem.fromMap(h as Map<String, dynamic>))
            .toList();
        for (final item in history) {
          await _storage.addHistory(item);
        }
      }
      
      // 导入生词本
      if (data['vocabulary'] != null) {
        final vocabulary = (data['vocabulary'] as List)
            .map((v) => VocabularyItem.fromMap(v as Map<String, dynamic>))
            .toList();
        for (final item in vocabulary) {
          await _storage.addVocabulary(item);
        }
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导入成功！收藏${(data['bookmarks'] as List?)?.length ?? 0}条，历史${(data['history'] as List?)?.length ?? 0}条，生词${(data['vocabulary'] as List?)?.length ?? 0}条'),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导入失败: $e'),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildUseLocalToggle() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SwitchListTile(
        title: const Text('使用本地词典'),
        subtitle: Text(
          _useLocalDict ? '优先查询本地 MDX 词典' : '使用在线词典 API',
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        value: _useLocalDict,
        onChanged: _dictionaries.isEmpty ? null : _toggleUseLocal,
        activeThumbColor: const Color(0xFF3457D5),
      ),
    );
  }

  Widget _buildDictionaryList() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          if (_dictionaries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(Icons.menu_book_outlined, size: 40, color: Colors.black26),
                  const SizedBox(height: 8),
                  const Text(
                    '暂无本地词典',
                    style: TextStyle(color: Colors.black45),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '点击下方按钮添加 MDX 格式词典',
                    style: TextStyle(color: Colors.black38, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ..._dictionaries.map((dict) => _buildDictionaryTile(dict)),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.add, color: Color(0xFF3457D5)),
            title: const Text(
              '添加词典',
              style: TextStyle(color: Color(0xFF3457D5), fontWeight: FontWeight.w600),
            ),
            onTap: _addDictionary,
          ),
        ],
      ),
    );
  }

  Widget _buildOnlineDictionarySource() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: RadioGroup<DictionarySource>(
        groupValue: _dictSource,
        onChanged: (v) => _setDictionarySource(v!),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                '在线词典源',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            RadioListTile<DictionarySource>(
              title: const Text('Free Dictionary (英英)'),
              subtitle: const Text('dictionaryapi.dev', style: TextStyle(fontSize: 12)),
              value: DictionarySource.freeDictionary,
              activeColor: const Color(0xFF3457D5),
            ),
            RadioListTile<DictionarySource>(
              title: const Text('Bing 词典 (英汉)'),
              subtitle: const Text('cn.bing.com/dict - 支持中文释义', style: TextStyle(fontSize: 12)),
              value: DictionarySource.bing,
              activeColor: const Color(0xFF3457D5),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildTranslationEngineSelector() {
    final textColor = _darkMode ? Colors.white : Colors.black87;
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black54;
    String selectorValue;
    switch (_transEngine) {
      case TranslationEngine.myMemory:
        selectorValue = '__myMemory__';
        break;
      case TranslationEngine.google:
        selectorValue = '__google__';
        break;
      case TranslationEngine.deepSeek:
        selectorValue = _currentSupplier?.id ?? '__myMemory__';
        break;
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _darkMode ? const Color(0xFF2A2A3E) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '翻译引擎',
            style: TextStyle(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButton<String>(
              value: selectorValue,
              isExpanded: true,
              underline: const SizedBox(),
              style: TextStyle(fontSize: 14, color: textColor),
              items: [
                const DropdownMenuItem(
                  value: '__myMemory__',
                  child: Text('MyMemory（免费）'),
                ),
                const DropdownMenuItem(
                  value: '__google__',
                  child: Text('Google 翻译（免费）'),
                ),
                const DropdownMenuItem(
                  value: '__sep__',
                  enabled: false,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '── AI 供应商 ──',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ),
                ..._suppliers.map(
                  (s) => DropdownMenuItem(
                    value: s.id,
                    child: Row(
                      children: [
                        if (s.isDefault)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(Icons.star, size: 14, color: Colors.amber.shade600),
                          ),
                        Flexible(child: Text(s.name, overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null && v != '__sep__') _onEngineOrSupplierChanged(v);
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '选择 AI 供应商后可使用其 API 翻译与分析',
            style: TextStyle(fontSize: 12, color: subtitleColor),
          ),
        ],
      ),
    );
  }

  Future<void> _onEngineOrSupplierChanged(String value) async {
    if (value == '__myMemory__') {
      await _setTranslationEngine(TranslationEngine.myMemory);
      return;
    }
    if (value == '__google__') {
      await _setTranslationEngine(TranslationEngine.google);
      return;
    }
    for (final s in _suppliers) {
      if (s.id == value) {
        setState(() {
          _transEngine = TranslationEngine.deepSeek;
          _activeSupplierId = s.id;
        });
        _applySupplierToForm(s);
        await _storage.setTranslationEngine(TranslationEngine.deepSeek);
        await _saveSuppliers();
        return;
      }
    }
  }

  Widget _buildSupplierPanel() {
    final cardColor = _darkMode ? const Color(0xFF2A2A3E) : Colors.white;
    final textColor = _darkMode ? Colors.white : Colors.black87;
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black54;
    final current = _currentSupplier;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'AI 供应商',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _showSupplierDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新增供应商'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF3457D5),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: DropdownButton<String>(
              value: current?.id,
              isExpanded: true,
              underline: const SizedBox(),
              style: TextStyle(fontSize: 14, color: textColor),
              items: _suppliers
                  .map((s) => DropdownMenuItem(
                        value: s.id,
                        child: Row(
                          children: [
                            if (s.isDefault)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Icon(Icons.star, size: 14, color: Colors.amber.shade600),
                              ),
                            Flexible(child: Text(s.name, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  for (final s in _suppliers) {
                    if (s.id == v) {
                      _selectSupplier(s);
                      break;
                    }
                  }
                }
              },
            ),
          ),
          if (current != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  '${current.protocol}://${current.host}',
                  style: TextStyle(fontSize: 12, color: subtitleColor),
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                if (!current.isDefault)
                  TextButton(
                    onPressed: _deleteSupplier,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('删除', style: TextStyle(fontSize: 13)),
                  ),
                TextButton(
                  onPressed: () => _showSupplierDialog(existing: current),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF3457D5),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('编辑', style: TextStyle(fontSize: 13)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                DropdownButton<String>(
                  value: _supplierProtocol,
                  underline: const SizedBox(),
                  style: TextStyle(fontSize: 14, color: textColor),
                  items: const [
                    DropdownMenuItem(value: 'https', child: Text('https')),
                    DropdownMenuItem(value: 'http', child: Text('http')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _supplierProtocol = v);
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _supplierHostController,
                    decoration: InputDecoration(
                      hintText: 'api.deepseek.com/v1',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _supplierKeyController,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: 'sk-xxxxxxxxxxxxxxxx',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saveSupplier,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3457D5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text('保存供应商设置'),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Text(
                  '模型选择',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                SizedBox(
                  height: 32,
                  child: OutlinedButton.icon(
                    onPressed: _isLoadingModels ? null : _fetchSupplierModels,
                    icon: _isLoadingModels
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 16),
                    label: Text(_isLoadingModels ? '获取中...' : '获取模型列表'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 12),
                      side: const BorderSide(color: Color(0xFF3457D5)),
                      foregroundColor: const Color(0xFF3457D5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_supplierModels.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _supplierModel.isNotEmpty ? _supplierModel : '（点击上方按钮获取模型列表）',
                  style: TextStyle(
                    fontSize: 14,
                    color: _darkMode ? Colors.white70 : Colors.black54,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButton<String>(
                  value: _supplierModels.contains(_supplierModel)
                      ? _supplierModel
                      : _supplierModels.first,
                  isExpanded: true,
                  underline: const SizedBox(),
                  style: TextStyle(
                    fontSize: 14,
                    color: textColor,
                  ),
                  items: _supplierModels
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) _selectSupplierModel(v);
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildDictionaryTile(LocalDictionary dict) {
    final isDefault = dict.id == _defaultDictId;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFF3457D5).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.menu_book, color: Color(0xFF3457D5), size: 20),
      ),
      title: Text(
        dict.name,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        dict.filePath.split('/').last,
        style: const TextStyle(fontSize: 12, color: Colors.black45),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF3457D5).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '默认',
                style: TextStyle(
                  fontSize: 11,
                  color: Color(0xFF3457D5),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.black54),
            onSelected: (value) {
              if (value == 'default') {
                _setDefaultDictionary(dict.id);
              } else if (value == 'remove') {
                _removeDictionary(dict);
              }
            },
            itemBuilder: (ctx) => [
              if (!isDefault)
                const PopupMenuItem(
                  value: 'default',
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline, size: 20),
                      SizedBox(width: 8),
                      Text('设为默认'),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'remove',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 20, color: Colors.red),
                    SizedBox(width: 8),
                    Text('删除', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      onTap: () => _setDefaultDictionary(dict.id),
    );
  }

  Widget _buildAboutTile() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _darkMode ? const Color(0xFF2A2A3E) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: const Icon(Icons.info_outline, color: Colors.black54),
        title: const Text('关于MWebReader'),
        subtitle: Text(
          _appVersion.isEmpty ? 'v1.8.3' : _appVersion,
          style: const TextStyle(fontSize: 12),
        ),
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('关于'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: Color(0xFF3457D5),
                          child: Icon(Icons.auto_stories, color: Colors.white, size: 30),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'MWebReader',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  if (_appVersion.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        _appVersion,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text('M 系列 · 专注英文网页阅读与翻译学习'),
                  const SizedBox(height: 8),
                  const Text('支持功能：', style: TextStyle(fontWeight: FontWeight.w600)),
                  const Text('• 收藏网页（分组管理）'),
                  const Text('• 浏览历史记录'),
                  const Text('• 单击单词查词典'),
                  const Text('• 长按句子翻译'),
                  const Text('• 整页翻译（中英对照）'),
                  const Text('• 字号 / 行距调节'),
                  const Text('• 桌面网站切换'),
                  const Text('• 夜间模式'),
                  const Text('• 阅读进度记忆'),
                  const Text('• 阅读时长统计'),
                  const Text('• 生词本'),
                  const Text('• 本地 MDX 词典支持'),
                  const Text('• 数据导入导出'),
                  const SizedBox(height: 8),
                  const Text('在线词典：dictionaryapi.dev, Bing'),
                  const Text('翻译服务：MyMemory, Google Translate, DeepSeek'),
                  const Text('本地词典：MDX/MDD 格式'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('知道了'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
