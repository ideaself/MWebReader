import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_supplier.dart';
import '../models/bookmark.dart';
import '../models/book.dart';
import '../models/dictionary.dart';
import '../models/history_item.dart';
import '../models/vocabulary_item.dart';
import '../services/dictionary_service.dart';
import '../services/translation_service.dart';

class StorageService {
  static const String _bookmarksKey = 'bookmarks';
  static const String _booksKey = 'books';
  static const String _historyKey = 'history';
  static const String _dictionariesKey = 'dictionaries';
  static const String _defaultDictionaryKey = 'default_dictionary_id';
  static const String _useLocalDictKey = 'use_local_dictionary';
  static const String _dictionarySourceKey = 'dictionary_source';
  static const String _translationEngineKey = 'translation_engine';
  static const String _deepSeekApiKeyKey = 'deepseek_api_key';
  static const String _aiSuppliersKey = 'ai_suppliers';
  static const String _aiActiveSupplierKey = 'ai_active_supplier_id';
  static const String _fontSizeKey = 'reader_font_size';
  static const String _lineHeightKey = 'reader_line_height';
  static const String _vocabularyKey = 'vocabulary';
  static const String _darkModeKey = 'dark_mode';
  static const String _readingProgressKey = 'reading_progress';
  static const String _readingStatsKey = 'reading_stats';
  static const String _offlineContentKey = 'offline_content';
  static const String _desktopModeSitesKey = 'desktop_mode_sites';

  // Bookmarks
  Future<List<Bookmark>> getBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_bookmarksKey);
    if (json == null) return _getDefaultBookmarks();
    return Bookmark.listFromJson(json);
  }

  Future<void> saveBookmarks(List<Bookmark> bookmarks) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bookmarksKey, Bookmark.listToJson(bookmarks));
  }

  Future<void> addBookmark(Bookmark bookmark) async {
    final bookmarks = await getBookmarks();
    bookmarks.insert(0, bookmark);
    await saveBookmarks(bookmarks);
  }

  Future<void> removeBookmark(String id) async {
    final bookmarks = await getBookmarks();
    bookmarks.removeWhere((b) => b.id == id);
    await saveBookmarks(bookmarks);
  }

  // Vocabulary
  Future<List<VocabularyItem>> getVocabulary() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_vocabularyKey);
    if (json == null) return [];
    return VocabularyItem.listFromJson(json);
  }

  Future<void> saveVocabulary(List<VocabularyItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_vocabularyKey, VocabularyItem.listToJson(items));
  }

  Future<void> addVocabulary(VocabularyItem item) async {
    final items = await getVocabulary();
    // 去重：如果同一单词已存在，不重复添加
    final exists = items.any((i) => i.word.toLowerCase() == item.word.toLowerCase());
    if (!exists) {
      items.insert(0, item);
      await saveVocabulary(items);
    }
  }

  Future<void> removeVocabulary(String id) async {
    final items = await getVocabulary();
    items.removeWhere((item) => item.id == id);
    await saveVocabulary(items);
  }

  Future<void> toggleMastered(String id) async {
    final items = await getVocabulary();
    final index = items.indexWhere((item) => item.id == id);
    if (index >= 0) {
      items[index].mastered = !items[index].mastered;
      await saveVocabulary(items);
    }
  }

  // Books
  Future<List<Book>> getBooks() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_booksKey);
    if (json == null) return [];
    return Book.listFromJson(json);
  }

  Future<void> saveBooks(List<Book> books) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_booksKey, Book.listToJson(books));
  }

  Future<void> addBook(Book book) async {
    final books = await getBooks();
    books.insert(0, book);
    await saveBooks(books);
  }

  Future<void> removeBook(String id) async {
    final books = await getBooks();
    books.removeWhere((b) => b.id == id);
    await saveBooks(books);
  }

  Future<void> updateBook(Book book) async {
    final books = await getBooks();
    final index = books.indexWhere((b) => b.id == book.id);
    if (index >= 0) {
      books[index] = book;
      await saveBooks(books);
    }
  }

  // History
  Future<List<HistoryItem>> getHistory({int max = 100}) async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_historyKey);
    if (json == null) return [];
    final list = HistoryItem.listFromJson(json);
    return list.take(max).toList();
  }

  Future<void> _saveHistory(List<HistoryItem> history, {int max = 100}) async {
    final prefs = await SharedPreferences.getInstance();
    final limited = history.take(max).toList();
    await prefs.setString(_historyKey, HistoryItem.listToJson(limited));
  }

  Future<void> addHistory(HistoryItem item) async {
    final history = await getHistory();
    history.removeWhere((h) => h.url == item.url);
    history.insert(0, item);
    await _saveHistory(history);
  }

  Future<void> removeHistory(String id) async {
    final history = await getHistory();
    history.removeWhere((h) => h.id == id);
    await _saveHistory(history);
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  // Dictionaries
  Future<List<LocalDictionary>> getDictionaries() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_dictionariesKey);
    if (json == null) return [];
    return LocalDictionary.listFromJson(json);
  }

  Future<void> saveDictionaries(List<LocalDictionary> dicts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dictionariesKey, LocalDictionary.listToJson(dicts));
  }

  Future<void> addDictionary(LocalDictionary dict) async {
    final dicts = await getDictionaries();
    dicts.add(dict);
    await saveDictionaries(dicts);
  }

  Future<void> removeDictionary(String id) async {
    final dicts = await getDictionaries();
    dicts.removeWhere((d) => d.id == id);
    await saveDictionaries(dicts);
    final defaultId = await getDefaultDictionaryId();
    if (defaultId == id) {
      await setDefaultDictionaryId(null);
    }
  }

  Future<String?> getDefaultDictionaryId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_defaultDictionaryKey);
  }

  Future<void> setDefaultDictionaryId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_defaultDictionaryKey);
    } else {
      await prefs.setString(_defaultDictionaryKey, id);
    }
  }

  Future<bool> getUseLocalDictionary() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useLocalDictKey) ?? false;
  }

  Future<void> setUseLocalDictionary(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useLocalDictKey, value);
  }

  // Dictionary source
  Future<DictionarySource> getDictionarySource() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_dictionarySourceKey) ?? 0;
    return DictionarySource.values[index.clamp(0, DictionarySource.values.length - 1)];
  }

  Future<void> setDictionarySource(DictionarySource source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_dictionarySourceKey, source.index);
  }

  // Translation engine
  Future<TranslationEngine> getTranslationEngine() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_translationEngineKey) ?? 0;
    return TranslationEngine.values[index.clamp(0, TranslationEngine.values.length - 1)];
  }

  Future<void> setTranslationEngine(TranslationEngine engine) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_translationEngineKey, engine.index);
  }

  // DeepSeek API Key (legacy, 迁移到 AI 供应商)
  Future<String?> getDeepSeekApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_deepSeekApiKeyKey);
  }

  Future<void> setDeepSeekApiKey(String? apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    if (apiKey == null || apiKey.isEmpty) {
      await prefs.remove(_deepSeekApiKeyKey);
    } else {
      await prefs.setString(_deepSeekApiKeyKey, apiKey);
    }
  }

  // AI 供应商（多供应商，含 DeepSeek 及自定义兼容 API）
  Future<List<AISupplier>> getAISuppliers() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_aiSuppliersKey);
    List<AISupplier> suppliers;
    if (json == null) {
      // 首次使用：迁移旧 DeepSeek 配置为默认供应商
      suppliers = [
        AISupplier.deepSeekDefault(
          apiKey: prefs.getString(_deepSeekApiKeyKey) ?? '',
          model: prefs.getString('deepseek_model') ?? '',
          models: _decodeStringList(prefs.getString('deepseek_models_list')),
        ),
      ];
      await prefs.setString(_aiSuppliersKey, AISupplier.listToJson(suppliers));
    } else {
      suppliers = AISupplier.listFromJson(json);
      if (suppliers.isEmpty || !suppliers.any((s) => s.isDefault)) {
        suppliers.insert(
            0, AISupplier.deepSeekDefault(apiKey: prefs.getString(_deepSeekApiKeyKey) ?? ''));
        await prefs.setString(_aiSuppliersKey, AISupplier.listToJson(suppliers));
      }
    }
    return suppliers;
  }

  Future<void> saveAISuppliers(List<AISupplier> suppliers) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_aiSuppliersKey, AISupplier.listToJson(suppliers));
  }

  Future<String?> getActiveSupplierId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_aiActiveSupplierKey);
  }

  Future<void> setActiveSupplierId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null || id.isEmpty) {
      await prefs.remove(_aiActiveSupplierKey);
    } else {
      await prefs.setString(_aiActiveSupplierKey, id);
    }
  }

  /// 当前激活供应商；无有效记录时回退默认供应商
  Future<AISupplier?> getActiveSupplier() async {
    final suppliers = await getAISuppliers();
    if (suppliers.isEmpty) return null;
    final activeId = await getActiveSupplierId();
    AISupplier? active;
    if (activeId != null) {
      for (final s in suppliers) {
        if (s.id == activeId) {
          active = s;
          break;
        }
      }
    }
    active ??= suppliers.firstWhere((s) => s.isDefault, orElse: () => suppliers.first);
    return active;
  }

  List<String> _decodeStringList(String? json) {
    if (json == null) return [];
    try {
      final list = jsonDecode(json) as List<dynamic>;
      return list.map((m) => m as String).toList();
    } catch (_) {
      return [];
    }
  }

  // Font size & line height (global defaults)
  Future<double> getFontSize({double defaultValue = 18.0}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_fontSizeKey) ?? defaultValue;
  }

  Future<void> saveFontSize(double fontSize) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, fontSize);
  }

  Future<double> getLineHeight({double defaultValue = 1.6}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_lineHeightKey) ?? defaultValue;
  }

  Future<void> saveLineHeight(double lineHeight) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_lineHeightKey, lineHeight);
  }

  // Per-site font size
  Future<Map<String, double>> getAllSiteFontSizes() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('site_font_sizes');
    if (json == null) return {};
    final map = jsonDecode(json) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
  }

  Future<double> getSiteFontSize(String url, {double? defaultValue}) async {
    final sites = await getAllSiteFontSizes();
    final domain = _extractDomain(url);
    if (sites.containsKey(domain)) return sites[domain]!;
    return defaultValue ?? await getFontSize();
  }

  Future<void> saveSiteFontSize(String url, double fontSize) async {
    final sites = await getAllSiteFontSizes();
    final domain = _extractDomain(url);
    sites[domain] = fontSize;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('site_font_sizes', jsonEncode(sites));
  }

  // Per-site line height
  Future<Map<String, double>> getAllSiteLineHeights() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('site_line_heights');
    if (json == null) return {};
    final map = jsonDecode(json) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
  }

  Future<double> getSiteLineHeight(String url, {double? defaultValue}) async {
    final sites = await getAllSiteLineHeights();
    final domain = _extractDomain(url);
    if (sites.containsKey(domain)) return sites[domain]!;
    return defaultValue ?? await getLineHeight();
  }

  Future<void> saveSiteLineHeight(String url, double lineHeight) async {
    final sites = await getAllSiteLineHeights();
    final domain = _extractDomain(url);
    sites[domain] = lineHeight;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('site_line_heights', jsonEncode(sites));
  }

  // Per-site zoom level
  Future<Map<String, double>> getAllSiteZoomLevels() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('site_zoom_levels');
    if (json == null) return {};
    final map = jsonDecode(json) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
  }

  Future<double?> getSiteZoomLevel(String url) async {
    final sites = await getAllSiteZoomLevels();
    final domain = _extractDomain(url);
    return sites[domain];
  }

  Future<void> saveSiteZoomLevel(String url, double zoomLevel) async {
    final sites = await getAllSiteZoomLevels();
    final domain = _extractDomain(url);
    sites[domain] = zoomLevel;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('site_zoom_levels', jsonEncode(sites));
  }

  // Dark mode
  Future<bool> getDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_darkModeKey) ?? false;
  }

  Future<void> setDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_darkModeKey, value);
  }

  // Reading progress (scroll position per URL)
  Future<Map<String, double>> getReadingProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_readingProgressKey);
    if (json == null) return {};
    final map = jsonDecode(json) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
  }

  Future<void> saveReadingProgress(String url, double position) async {
    final progress = await getReadingProgress();
    progress[url] = position;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_readingProgressKey, jsonEncode(progress));
  }

  Future<double?> getReadingPosition(String url) async {
    final progress = await getReadingProgress();
    return progress[url];
  }

  // Reading stats
  Future<Map<String, dynamic>> getReadingStats() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_readingStatsKey);
    if (json == null) {
      return {
        'totalSeconds': 0,
        'totalWords': 0,
        'sessions': 0,
        'articles': 0,
        'dailyStats': {},
      };
    }
    return jsonDecode(json) as Map<String, dynamic>;
  }

  Future<void> saveReadingStats(Map<String, dynamic> stats) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_readingStatsKey, jsonEncode(stats));
  }

  Future<void> recordReadingSession(int seconds, int words) async {
    final stats = await getReadingStats();
    stats['totalSeconds'] = (stats['totalSeconds'] ?? 0) + seconds;
    stats['totalWords'] = (stats['totalWords'] ?? 0) + words;
    stats['sessions'] = (stats['sessions'] ?? 0) + 1;
    
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final dailyStats = Map<String, dynamic>.from(stats['dailyStats'] ?? {});
    final todayData = Map<String, dynamic>.from(dailyStats[today] ?? {'seconds': 0, 'words': 0});
    todayData['seconds'] = (todayData['seconds'] ?? 0) + seconds;
    todayData['words'] = (todayData['words'] ?? 0) + words;
    dailyStats[today] = todayData;
    stats['dailyStats'] = dailyStats;
    
    await saveReadingStats(stats);
  }

  Future<void> incrementArticleCount() async {
    final stats = await getReadingStats();
    stats['articles'] = (stats['articles'] ?? 0) + 1;
    await saveReadingStats(stats);
  }

  // Offline content
  Future<Map<String, String>> getOfflineContents() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_offlineContentKey);
    if (json == null) return {};
    final map = jsonDecode(json) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, v as String));
  }

  Future<void> saveOfflineContent(String url, String html) async {
    final contents = await getOfflineContents();
    contents[url] = html;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_offlineContentKey, jsonEncode(contents));
  }

  Future<String?> getOfflineContent(String url) async {
    final contents = await getOfflineContents();
    return contents[url];
  }

  Future<void> removeOfflineContent(String url) async {
    final contents = await getOfflineContents();
    contents.remove(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_offlineContentKey, jsonEncode(contents));
  }

  Future<bool> hasOfflineContent(String url) async {
    final contents = await getOfflineContents();
    return contents.containsKey(url);
  }

  Future<void> cleanDuplicateVocabulary() async {
    final items = await getVocabulary();
    final seen = <String>{};
    final unique = <VocabularyItem>[];
    for (final item in items) {
      final key = item.word.toLowerCase();
      if (!seen.contains(key)) {
        seen.add(key);
        unique.add(item);
      }
    }
    if (unique.length < items.length) {
      await saveVocabulary(unique);
    }
  }

  List<Bookmark> _getDefaultBookmarks() {
    return [
      Bookmark(
        id: 'bbc',
        title: 'BBC',
        url: 'https://www.bbc.com/news/world',
        createdAt: DateTime.now(),
      ),
      Bookmark(
        id: 'reuters',
        title: 'Reuters',
        url: 'https://www.reuters.com',
        createdAt: DateTime.now(),
      ),
      Bookmark(
        id: 'cnn',
        title: 'CNN',
        url: 'https://www.cnn.com/world',
        createdAt: DateTime.now(),
      ),
    ];
  }

  // Desktop mode sites
  Future<List<String>> getDesktopModeSites() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_desktopModeSitesKey);
    if (json == null) return [];
    final list = jsonDecode(json) as List<dynamic>;
    return list.cast<String>();
  }

  Future<void> saveDesktopModeSites(List<String> sites) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_desktopModeSitesKey, jsonEncode(sites));
  }

  Future<void> addDesktopModeSite(String domain) async {
    final sites = await getDesktopModeSites();
    if (!sites.contains(domain)) {
      sites.add(domain);
      await saveDesktopModeSites(sites);
    }
  }

  Future<void> removeDesktopModeSite(String domain) async {
    final sites = await getDesktopModeSites();
    sites.remove(domain);
    await saveDesktopModeSites(sites);
  }

  Future<bool> isDesktopModeSite(String url) async {
    final sites = await getDesktopModeSites();
    final domain = _extractDomain(url);
    return sites.contains(domain);
  }

  String _extractDomain(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.host;
    } catch (e) {
      return url;
    }
  }

  // Custom AI Prompt
  static const String _customAIPromptKey = 'custom_ai_prompt';
  static const String _deepSeekModelKey = 'deepseek_model';
  static const String _deepSeekModelsKey = 'deepseek_models_list';

  Future<String?> getCustomAIPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_customAIPromptKey);
  }

  Future<void> saveCustomAIPrompt(String prompt) async {
    final prefs = await SharedPreferences.getInstance();
    if (prompt.isEmpty) {
      await prefs.remove(_customAIPromptKey);
    } else {
      await prefs.setString(_customAIPromptKey, prompt);
    }
  }

  // DeepSeek model selection
  Future<String?> getDeepSeekModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_deepSeekModelKey);
  }

  Future<void> setDeepSeekModel(String? model) async {
    final prefs = await SharedPreferences.getInstance();
    if (model == null || model.isEmpty) {
      await prefs.remove(_deepSeekModelKey);
    } else {
      await prefs.setString(_deepSeekModelKey, model);
    }
  }

  // DeepSeek models list cache
  Future<List<String>> getDeepSeekModelsList() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_deepSeekModelsKey);
    if (json == null) return [];
    final list = jsonDecode(json) as List<dynamic>;
    return list.cast<String>();
  }

  Future<void> saveDeepSeekModelsList(List<String> models) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_deepSeekModelsKey, jsonEncode(models));
  }
}
