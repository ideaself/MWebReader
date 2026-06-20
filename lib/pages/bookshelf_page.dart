import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/book.dart';
import '../services/storage_service.dart';
import '../services/epub_service.dart';
import '../services/mobi_service.dart';
import 'book_reader_page.dart';

class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key});

  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> {
  List<Book> _books = [];
  bool _isLoading = true;
  final _storage = StorageService();
  final _epubService = EpubService();
  final _mobiService = MobiService();

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  Future<void> _loadBooks() async {
    setState(() => _isLoading = true);
    try {
      final books = await _storage.getBooks();
      setState(() {
        _books = books;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _importBook() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['epub', 'mobi', 'azw3', 'azw', 'txt', 'pdf'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.path != null) {
          // 显示加载提示
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('正在导入书籍...'),
                duration: Duration(seconds: 1),
              ),
            );
          }

          // 复制文件到应用目录
          final appDir = await getApplicationDocumentsDirectory();
          final booksDir = Directory('${appDir.path}/books');
          if (!await booksDir.exists()) {
            await booksDir.create(recursive: true);
          }

          final fileName = file.name;
          final destPath = '${booksDir.path}/$fileName';
          await File(file.path!).copy(destPath);

          // 根据文件后缀创建书籍对象
          Book? book;
          final lower = fileName.toLowerCase();
          if (lower.endsWith('.epub')) {
            book = await _epubService.createBookFromFile(destPath);
          } else if (lower.endsWith('.mobi') ||
              lower.endsWith('.azw3') ||
              lower.endsWith('.azw')) {
            book = await _mobiService.createBookFromFile(destPath);
          } else {
            book = Book(
              id: 'book_${DateTime.now().millisecondsSinceEpoch}',
              title: fileName.replaceAll(RegExp(r'\.[^.]+$'), ''),
              author: 'Unknown',
              filePath: destPath,
              addedAt: DateTime.now(),
            );
          }

          book ??= Book(
            id: 'book_${DateTime.now().millisecondsSinceEpoch}',
            title: fileName.replaceAll(RegExp(r'\.[^.]+$'), ''),
            author: 'Unknown',
            filePath: destPath,
            addedAt: DateTime.now(),
          );

          await _storage.addBook(book);
          await _loadBooks();

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('已导入: ${book.title}'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('导入失败: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteBook(Book book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('删除书籍'),
        content: Text('确定删除「${book.title}」吗？'),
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
      try {
        // 删除文件
        final file = File(book.filePath);
        if (await file.exists()) {
          await file.delete();
        }
        // 删除封面
        if (book.coverPath.isNotEmpty) {
          final coverFile = File(book.coverPath);
          if (await coverFile.exists()) {
            await coverFile.delete();
          }
        }
        // 从存储中删除
        await _storage.removeBook(book.id);
        await _loadBooks();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已删除'),
              duration: Duration(seconds: 1),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('删除失败: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _openBook(Book book) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => BookReaderPage(book: book),
      ),
    ).then((_) => _loadBooks()); // 返回时刷新
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          '书架',
          style: TextStyle(
            color: Color(0xFF1A1A2E),
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: Color(0xFF3457D5), size: 28),
            tooltip: '导入书籍',
            onPressed: _importBook,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF3457D5)))
          : _books.isEmpty
              ? _buildEmptyState()
              : _buildBookGrid(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: const Color(0xFF3457D5).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.menu_book_outlined,
                size: 52,
                color: Color(0xFF3457D5),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              '书架是空的',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1A1A2E),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '支持 EPUB / MOBI / AZW3 格式',
              style: TextStyle(color: Colors.black45, fontSize: 13),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: _importBook,
              icon: const Icon(Icons.add, size: 20),
              label: const Text('导入电子书'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3457D5),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookGrid() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.62,
        crossAxisSpacing: 12,
        mainAxisSpacing: 16,
      ),
      itemCount: _books.length,
      itemBuilder: (ctx, index) {
        return _buildBookItem(_books[index]);
      },
    );
  }

  Widget _buildBookItem(Book book) {
    String format = _getBookFormat(book.filePath);
    return GestureDetector(
      onTap: () => _openBook(book),
      onLongPress: () => _showBookMenu(book),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: book.coverPath.isNotEmpty
                    ? Image.file(
                        File(book.coverPath),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        errorBuilder: (_, __, ___) => _buildPlaceholderCover(book, format),
                      )
                    : _buildPlaceholderCover(book, format),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            book.title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1A1A2E),
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            book.author,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildPlaceholderCover(Book book, String format) {
    final colors = const [
      Color(0xFF3457D5),
      Color(0xFFE88D2E),
      Color(0xFF2DB489),
      Color(0xFFD53F8C),
      Color(0xFF6B46C1),
      Color(0xFFC8643A),
    ];
    int hash = book.title.isEmpty ? 0 : book.title.codeUnitAt(0);
    final color = colors[hash % colors.length];

    return Container(
      color: color.withValues(alpha: 0.2),
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Align(
            alignment: Alignment.topRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                format,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          const Spacer(),
          Icon(Icons.menu_book, size: 36, color: color),
          const SizedBox(height: 8),
          Text(
            book.title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  String _getBookFormat(String filePath) {
    final lower = filePath.toLowerCase();
    if (lower.endsWith('.epub')) return 'EPUB';
    if (lower.endsWith('.mobi')) return 'MOBI';
    if (lower.endsWith('.azw3')) return 'AZW3';
    if (lower.endsWith('.azw')) return 'AZW';
    if (lower.endsWith('.pdf')) return 'PDF';
    if (lower.endsWith('.txt')) return 'TXT';
    return 'BOOK';
  }

  void _showBookMenu(Book book) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.menu_book, color: Color(0xFF3457D5)),
              title: const Text('开始阅读'),
              onTap: () {
                Navigator.of(ctx).pop();
                _openBook(book);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('删除', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteBook(book);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
