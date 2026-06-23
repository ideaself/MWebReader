import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/bookmark.dart';
import '../models/history_item.dart';
import '../models/vocabulary_item.dart';
import '../services/storage_service.dart';
import '../widgets/add_bookmark_dialog.dart';
import '../widgets/dictionary_dialog.dart';
import '../widgets/favicon_widget.dart';
import 'reader_page.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  List<Bookmark> _bookmarks = [];
  List<HistoryItem> _history = [];
  List<VocabularyItem> _vocabulary = [];
  final _storage = StorageService();
  bool _isLoadingBookmarks = true;
  bool _isLoadingHistory = true;
  bool _isLoadingVocabulary = true;
  bool _darkMode = false;
  String _selectedFolder = '全部';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    _loadBookmarks();
    _loadHistory();
    _loadVocabulary();
    _loadDarkMode();
  }

  Future<void> _loadDarkMode() async {
    final darkMode = await _storage.getDarkMode();
    if (mounted) {
      setState(() {
        _darkMode = darkMode;
      });
    }
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      setState(() {});
      if (_tabController.index == 2) {
        _loadVocabulary();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 从后台 / 其他页面返回时刷新数据
      _loadBookmarks();
      _loadHistory();
      _loadVocabulary();
      _loadDarkMode();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadBookmarks() async {
    final list = await _storage.getBookmarks();
    if (mounted) {
      setState(() {
        _bookmarks = list;
        _isLoadingBookmarks = false;
      });
    }
  }

  List<String> _getFolders() {
    final folders = _bookmarks.map((b) => b.folder).toSet().toList();
    folders.sort();
    return ['全部', ...folders.where((f) => f != '全部')];
  }

  Future<void> _saveFolderOrder(List<String> order) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('folder_order', order);
  }

  Future<List<String>> _loadFolderOrder() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList('folder_order') ?? [];
  }

  List<Bookmark> _getFilteredBookmarks() {
    if (_selectedFolder == '全部') return _bookmarks;
    return _bookmarks.where((b) => b.folder == _selectedFolder).toList();
  }

  Future<void> _loadHistory() async {
    final list = await _storage.getHistory(max: 100);
    if (mounted) {
      setState(() {
        _history = list;
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _loadVocabulary() async {
    final list = await _storage.getVocabulary();
    if (mounted) {
      setState(() {
        _vocabulary = list;
        _isLoadingVocabulary = false;
      });
    }
  }

  Future<void> _addBookmark() async {
    final folders = _getFolders().where((f) => f != '全部').toList();
    final result = await showDialog<Bookmark>(
      context: context,
      builder: (ctx) => AddBookmarkDialog(
        initialFolder: _selectedFolder != '全部' ? _selectedFolder : null,
        existingFolders: folders,
      ),
    );
    if (result != null) {
      await _storage.addBookmark(result);
      await _loadBookmarks();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已添加收藏'),
            duration: Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _deleteBookmark(Bookmark bookmark) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除收藏'),
        content: Text('确定删除「${bookmark.title}」吗？'),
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
      await _storage.removeBookmark(bookmark.id);
      await _loadBookmarks();
    }
  }

  Future<void> _deleteHistory(HistoryItem item) async {
    await _storage.removeHistory(item.id);
    await _loadHistory();
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('清空历史记录'),
        content: const Text('确定要清空所有浏览历史吗？此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await _storage.clearHistory();
      await _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已清空历史记录'),
            duration: Duration(seconds: 1),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openReaderFromBookmark(Bookmark bookmark) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ReaderPage(
          url: bookmark.url,
          title: bookmark.title,
        ),
      ),
    ).then((_) {
      _loadBookmarks();
      _loadHistory();
      _loadVocabulary();
    });
  }

  void _openReaderFromHistory(HistoryItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ReaderPage(
          url: item.url,
          title: item.title,
        ),
      ),
    ).then((_) {
      _loadBookmarks();
      _loadHistory();
      _loadVocabulary();
    });
  }

  String _formatDateTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _darkMode ? const Color(0xFF1A1A2E) : const Color(0xFFF9F9FB);
    final textColor = _darkMode ? Colors.white : const Color(0xFF1A1A2E);
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black54;
    
    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 12),
              child: Row(
                children: [
                  Text(
                    '阅界',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.settings_outlined, size: 26, color: textColor),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (ctx) => const SettingsPage()),
                      );
                    },
                  ),
                  IconButton(
                    icon: Icon(Icons.info_outline, size: 26, color: textColor),
                    onPressed: _showTips,
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF3457D5),
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              labelColor: const Color(0xFF3457D5),
              unselectedLabelColor: subtitleColor,
              labelStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              tabs: const [
                Tab(text: '收藏'),
                Tab(text: '历史'),
                Tab(text: '生词'),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildBookmarksView(),
                  _buildHistoryView(),
                  _buildVocabularyView(),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _tabController.index == 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFD6E0FF),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: InkWell(
                onTap: _addBookmark,
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.bookmark_add_outlined,
                        color: Color(0xFF3457D5), size: 22),
                    SizedBox(width: 6),
                    Text(
                      '添加收藏',
                      style: TextStyle(
                        color: Color(0xFF3457D5),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : _tabController.index == 1 && _history.isNotEmpty
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5D6D6),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: InkWell(
                    onTap: _confirmClearHistory,
                    borderRadius: BorderRadius.circular(14),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.delete_outline,
                            color: Color(0xFFC9302C), size: 22),
                        SizedBox(width: 6),
                        Text(
                          '清空历史',
                          style: TextStyle(
                            color: Color(0xFFC9302C),
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : null,
    );
  }

  Widget _buildBookmarksView() {
    if (_isLoadingBookmarks) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_bookmarks.isEmpty) {
      return _buildEmptyState();
    }
    
    final folders = _getFolders();
    final filteredBookmarks = _getFilteredBookmarks();
    
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ReorderableListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (oldIndex < newIndex) newIndex -= 1;
                final foldersList = folders.where((f) => f != '全部').toList();
                final item = foldersList.removeAt(oldIndex);
                foldersList.insert(newIndex, item);
                _saveFolderOrder(['全部', ...foldersList]);
              });
            },
            children: [
              for (var index = 0; index < folders.length; index++)
                _buildFolderChip(folders[index], index),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
            itemCount: filteredBookmarks.length,
            onReorder: (oldIndex, newIndex) {
              // 在筛选模式下禁用排序
              if (_selectedFolder != '全部') return;
              setState(() {
                if (oldIndex < newIndex) newIndex -= 1;
                final item = _bookmarks.removeAt(oldIndex);
                _bookmarks.insert(newIndex, item);
              });
              _storage.saveBookmarks(_bookmarks);
            },
            itemBuilder: (ctx, index) {
              final bookmark = filteredBookmarks[index];
              return _buildBookmarkTile(bookmark);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFolderChip(String folder, int index) {
    final isSelected = _selectedFolder == folder;
    final count = folder == '全部' 
        ? _bookmarks.length 
        : _bookmarks.where((b) => b.folder == folder).length;
    
    if (folder == '全部') {
      return Padding(
        key: ValueKey('folder_$folder'),
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          label: Text('$folder ($count)'),
          selected: isSelected,
          onSelected: (selected) {
            setState(() => _selectedFolder = folder);
          },
          selectedColor: const Color(0xFF3457D5).withValues(alpha: 0.15),
          checkmarkColor: const Color(0xFF3457D5),
          labelStyle: TextStyle(
            color: isSelected ? const Color(0xFF3457D5) : Colors.black54,
            fontSize: 13,
          ),
          side: BorderSide(
            color: isSelected ? const Color(0xFF3457D5) : Colors.grey.shade300,
          ),
        ),
      );
    }
    
    return Padding(
      key: ValueKey('folder_$folder'),
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilterChip(
            label: Text('$folder ($count)'),
            selected: isSelected,
            onSelected: (selected) {
              setState(() => _selectedFolder = folder);
            },
            selectedColor: const Color(0xFF3457D5).withValues(alpha: 0.15),
            checkmarkColor: const Color(0xFF3457D5),
            labelStyle: TextStyle(
              color: isSelected ? const Color(0xFF3457D5) : Colors.black54,
              fontSize: 13,
            ),
            side: BorderSide(
              color: isSelected ? const Color(0xFF3457D5) : Colors.grey.shade300,
            ),
          ),
          GestureDetector(
            onTap: () => _showDeleteFolderDialog(folder),
            child: Container(
              width: 16,
              height: 16,
              margin: const EdgeInsets.only(left: 2),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close, size: 12, color: Colors.grey.shade600),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteFolderDialog(String folder) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除分组'),
        content: Text('确定删除分组「$folder」吗？该分组下的收藏将移至"默认"分组。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              // 将该分组下的收藏移到默认分组
              final updatedBookmarks = _bookmarks.map((b) {
                if (b.folder == folder) {
                  return Bookmark(
                    id: b.id,
                    title: b.title,
                    url: b.url,
                    createdAt: b.createdAt,
                    folder: '默认',
                  );
                }
                return b;
              }).toList();
              _storage.saveBookmarks(updatedBookmarks).then((_) {
                _loadBookmarks();
                setState(() => _selectedFolder = '全部');
              });
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (oldIndex < newIndex) newIndex -= 1;
      final item = _bookmarks.removeAt(oldIndex);
      _bookmarks.insert(newIndex, item);
    });
    _storage.saveBookmarks(_bookmarks);
  }

  void _showCreateFolderDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('新建分组'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: '输入分组名称',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty && name != '全部') {
                // 添加一个空收藏来创建分组
                final bookmark = Bookmark(
                  id: 'bkmk_${DateTime.now().millisecondsSinceEpoch}_folder',
                  title: '示例站点',
                  url: 'https://example.com',
                  createdAt: DateTime.now(),
                  folder: name,
                );
                _storage.addBookmark(bookmark).then((_) {
                  _loadBookmarks();
                  setState(() => _selectedFolder = name);
                });
              }
              Navigator.of(ctx).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3457D5),
            ),
            child: const Text('创建', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildBookmarkTile(Bookmark bookmark) {
    final domain = _extractDomain(bookmark.url);
    final titleColor = _darkMode ? Colors.white : const Color(0xFF1A1A2E);
    final subtitleColor = _darkMode ? Colors.white54 : Colors.black45;
    
    return ListTile(
      key: ValueKey(bookmark.id),
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: _getIconColor(bookmark.title),
            borderRadius: BorderRadius.circular(6),
          ),
          child: domain.isNotEmpty
              ? FaviconWidget(
                  domain: domain,
                  size: 28,
                  fallbackColor: _getIconColor(bookmark.title),
                  fallbackText: bookmark.title.isNotEmpty ? bookmark.title[0].toUpperCase() : '?',
                )
              : Center(
                  child: Text(
                    bookmark.title.isNotEmpty ? bookmark.title[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
        ),
      ),
      title: Text(
        bookmark.title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: titleColor,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bookmark.url,
            style: TextStyle(fontSize: 12, color: subtitleColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (bookmark.folder != '默认')
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF3457D5).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  bookmark.folder,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF3457D5)),
                ),
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.black54, size: 20),
            onPressed: () => _showBookmarkMenu(bookmark),
            constraints: const BoxConstraints(maxWidth: 32, maxHeight: 32),
            padding: EdgeInsets.zero,
          ),
          Icon(Icons.drag_handle, color: Colors.grey.shade400, size: 20),
        ],
      ),
      onTap: () => _openReaderFromBookmark(bookmark),
    );
  }

  Widget _buildHistoryView() {
    if (_isLoadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_history.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              '暂无浏览记录',
              style: TextStyle(color: Colors.black54, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              '打开网页后会自动记录',
              style: TextStyle(color: Colors.black38, fontSize: 13),
            ),
          ],
        ),
      );
    }
    // 按日期分组
    final groups = <String, List<HistoryItem>>{};
    for (final item in _history) {
      final dateKey = _formatDateKey(item.visitedAt);
      groups.putIfAbsent(dateKey, () => []).add(item);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
      itemCount: groups.length,
      itemBuilder: (ctx, groupIndex) {
        final dateKey = groups.keys.elementAt(groupIndex);
        final items = groups[dateKey]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (groupIndex > 0) const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                dateKey,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: items.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: Colors.grey.shade200,
                ),
                itemBuilder: (ctx, idx) {
                  final item = items[idx];
                  return _buildHistoryTile(item);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  String _formatDateKey(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thatDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(thatDay).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    if (diff == 2) return '前天';
    if (diff < 7) return '$diff 天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Widget _buildHistoryTile(HistoryItem item) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.public,
          size: 18,
          color: Colors.grey.shade600,
        ),
      ),
      title: Text(
        item.title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: Color(0xFF1A1A2E),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          '${_formatDateTime(item.visitedAt)} · ${item.url}',
          style: const TextStyle(fontSize: 12, color: Colors.black45),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      trailing: IconButton(
        icon: Icon(Icons.close, size: 18, color: Colors.grey.shade400),
        onPressed: () => _deleteHistory(item),
        constraints: const BoxConstraints(maxWidth: 32, maxHeight: 32),
        padding: EdgeInsets.zero,
      ),
      onTap: () => _openReaderFromHistory(item),
    );
  }

  Widget _buildVocabularyView() {
    if (_isLoadingVocabulary) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_vocabulary.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.school_outlined, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            const Text(
              '还没有生词',
              style: TextStyle(color: Colors.black45, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              '阅读时点击单词即可添加',
              style: TextStyle(color: Colors.black38, fontSize: 13),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
      itemCount: _vocabulary.length,
      itemBuilder: (ctx, index) {
        final item = _vocabulary[index];
        return _buildVocabularyTile(item);
      },
    );
  }

  Widget _buildVocabularyTile(VocabularyItem item) {
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.red,
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) async {
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('删除生词'),
            content: Text('确定删除「${item.word}」吗？'),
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
      },
      onDismissed: (_) => _deleteVocabulary(item),
      child: GestureDetector(
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => DictionaryDialog(word: item.word),
          );
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: item.mastered ? Colors.grey.shade50 : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: item.mastered ? Colors.grey.shade200 : const Color(0xFFE5E7EB),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.word,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: item.mastered ? Colors.grey : const Color(0xFF1A1A2E),
                      decoration: item.mastered ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _toggleMastered(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: item.mastered ? const Color(0xFF2DB489).withValues(alpha: 0.1) : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.mastered ? '已掌握' : '未掌握',
                        style: TextStyle(
                          fontSize: 11,
                          color: item.mastered ? const Color(0xFF2DB489) : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            Text(
              item.definition,
              style: const TextStyle(fontSize: 13, color: Colors.black54, height: 1.4),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _deleteVocabulary(VocabularyItem item) async {
    await _storage.removeVocabulary(item.id);
    await _loadVocabulary();
  }

  Future<void> _toggleMastered(VocabularyItem item) async {
    await _storage.toggleMastered(item.id);
    await _loadVocabulary();
  }

  String _extractDomain(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.host;
    } catch (e) {
      return '';
    }
  }

  Color _getIconColor(String name) {
    final colors = const [
      Color(0xFF3457D5),
      Color(0xFFE88D2E),
      Color(0xFF2DB489),
      Color(0xFFD53F8C),
      Color(0xFF6B46C1),
    ];
    int hash = name.isEmpty ? 0 : name.codeUnitAt(0);
    return colors[hash % colors.length];
  }

  void _showBookmarkMenu(Bookmark bookmark) {
    final folders = _getFolders().where((f) => f != '全部').toList();
    
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.open_in_new, color: Color(0xFF3457D5)),
              title: const Text('打开阅读'),
              onTap: () {
                Navigator.of(ctx).pop();
                _openReaderFromBookmark(bookmark);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_outlined, color: Color(0xFF3457D5)),
              title: const Text('移动到分组'),
              trailing: Text(bookmark.folder, style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
              onTap: () {
                Navigator.of(ctx).pop();
                _showMoveToFolderDialog(bookmark, folders);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('删除收藏', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteBookmark(bookmark);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showMoveToFolderDialog(Bookmark bookmark, List<String> folders) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('移动到分组'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: folders.length,
            itemBuilder: (ctx, index) {
              final folder = folders[index];
              final isSelected = bookmark.folder == folder;
              return ListTile(
                leading: Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: isSelected ? const Color(0xFF3457D5) : Colors.grey,
                ),
                title: Text(folder),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  if (folder != bookmark.folder) {
                    // 创建新的bookmark对象并更新
                    final updatedBookmarks = _bookmarks.map((b) {
                      if (b.id == bookmark.id) {
                        return Bookmark(
                          id: b.id,
                          title: b.title,
                          url: b.url,
                          createdAt: b.createdAt,
                          folder: folder,
                        );
                      }
                      return b;
                    }).toList();
                    await _storage.saveBookmarks(updatedBookmarks);
                    await _loadBookmarks();
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bookmark_border, size: 60, color: Color(0xFFD1D5DB)),
          const SizedBox(height: 16),
          const Text(
            '还没有收藏',
            style: TextStyle(color: Colors.black45, fontSize: 16),
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: _addBookmark,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              side: const BorderSide(color: Color(0xFF3457D5)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text(
              '添加第一个收藏',
              style: TextStyle(color: Color(0xFF3457D5), fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  void _showTips() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('使用帮助'),
        content: const SingleChildScrollView(
          child: ListBody(
            children: [
              _TipItem(icon: Icons.open_in_new, title: '跳转', desc: '开启后可点击超链接跳转'),
              SizedBox(height: 12),
              _TipItem(icon: Icons.text_fields, title: '选词', desc: '开启后单击单词查词典，长按句子翻译'),
              SizedBox(height: 12),
              _TipItem(icon: Icons.search, title: '查词典', desc: '单击单词 / 选中单词弹出词典'),
              SizedBox(height: 12),
              _TipItem(icon: Icons.translate, title: '翻译句子', desc: '长按句子 / 选中整句翻译'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

}


class _TipItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;

  const _TipItem({
    required this.icon,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: const Color(0xFF3457D5)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: const TextStyle(color: Colors.black45, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
