import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:epubx/epubx.dart' as epubx_lib;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import '../models/book.dart';

class EpubChapter {
  final String title;
  final String content; // 原始 HTML
  final int index;

  EpubChapter({
    required this.title,
    required this.content,
    required this.index,
  });
}

class EpubEmbeddedImage {
  final String name; // 在 EPUB 中的相对路径
  final Uint8List bytes;

  EpubEmbeddedImage({required this.name, required this.bytes});
}

class EpubBookData {
  final String title;
  final String author;
  final Uint8List? coverImage;
  final List<EpubChapter> chapters;
  final Map<String, EpubEmbeddedImage> images; // path -> image

  EpubBookData({
    required this.title,
    required this.author,
    this.coverImage,
    required this.chapters,
    this.images = const {},
  });
}

/// EPUB 解析与渲染服务
class EpubService {
  static final EpubService _instance = EpubService._internal();
  factory EpubService() => _instance;
  EpubService._internal();

  /// 解析 epub 文件，返回书籍信息、章节列表、内嵌图片等
  Future<EpubBookData?> parseEpub(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;

      // 读取完整 epub 文件字节
      final bytes = await file.readAsBytes();
      final book = await epubx_lib.EpubReader.readBook(bytes);

      // 封面
      Uint8List? coverImage;
      if (book.CoverImage != null) {
        try {
          coverImage = Uint8List.fromList(img.encodeJpg(book.CoverImage!));
        } catch (_) {
          coverImage = null;
        }
      }

      // 章节
      final chapters = <EpubChapter>[];
      _extractChapters(book.Chapters, chapters);

      // 提取内嵌图片
      final images = <String, EpubEmbeddedImage>{};
      try {
        final epubArchive = ZipDecoder().decodeBytes(bytes);
        for (final file in epubArchive.files) {
          if (file.isFile) {
            final lowerName = file.name.toLowerCase();
            if (lowerName.endsWith('.jpg') ||
                lowerName.endsWith('.jpeg') ||
                lowerName.endsWith('.png') ||
                lowerName.endsWith('.gif') ||
                lowerName.endsWith('.webp')) {
              try {
                final content = file.content as List<int>;
                final imageBytes = Uint8List.fromList(content);
                if (imageBytes.isNotEmpty) {
                  // 规范化为相对路径（去除开头的 OEBPS/ 或其它目录）
                  String normalized = file.name.replaceAll('\\', '/');
                  images[normalized] = EpubEmbeddedImage(
                    name: normalized,
                    bytes: imageBytes,
                  );
                  // 同时加入不含前缀的版本以提高匹配概率
                  if (normalized.contains('/')) {
                    final parts = normalized.split('/');
                    if (parts.length > 2) {
                      final short = parts.sublist(1).join('/');
                      images.putIfAbsent(
                        short,
                        () => EpubEmbeddedImage(name: short, bytes: imageBytes),
                      );
                    }
                    final baseName = parts.last;
                    images.putIfAbsent(
                      baseName,
                      () => EpubEmbeddedImage(name: baseName, bytes: imageBytes),
                    );
                  }
                }
              } catch (_) {
                // 忽略图片解码错误
              }
            }
          }
        }
      } catch (_) {
        // zip 解压失败不影响核心流程
      }

      return EpubBookData(
        title: book.Title ?? 'Unknown Title',
        author: book.AuthorList?.isNotEmpty == true
            ? book.AuthorList!.where((a) => a != null).join(', ')
            : (book.Author ?? 'Unknown Author'),
        coverImage: coverImage,
        chapters: chapters,
        images: images,
      );
    } catch (e) {
      // ignore: avoid_print
      print('EpubService parseEpub error: $e');
      return null;
    }
  }

  void _extractChapters(List<epubx_lib.EpubChapter>? items, List<EpubChapter> chapters) {
    if (items == null) return;
    for (final chapter in items) {
      if (chapter.HtmlContent != null && chapter.HtmlContent!.isNotEmpty) {
        chapters.add(EpubChapter(
          title: chapter.Title?.trim().isNotEmpty == true
              ? chapter.Title!
              : 'Chapter ${chapters.length + 1}',
          content: chapter.HtmlContent!,
          index: chapters.length,
        ));
      }
      // 递归处理子章节
      _extractChapters(chapter.SubChapters, chapters);
    }
  }

  /// 创建 Book 对象
  Future<Book?> createBookFromFile(String filePath) async {
    try {
      final file = File(filePath);
      final fileName = file.path.split('/').last;
      final nameWithoutExt = fileName.replaceAll(RegExp(r'\.[^.]+$'), '');

      String coverPath = '';
      final epub = await parseEpub(filePath);
      if (epub != null && epub.coverImage != null) {
        final appDir = await getApplicationDocumentsDirectory();
        final coversDir = Directory('${appDir.path}/book_covers');
        if (!await coversDir.exists()) {
          await coversDir.create(recursive: true);
        }
        final coverFile = File('${coversDir.path}/${nameWithoutExt}_cover.jpg');
        await coverFile.writeAsBytes(epub.coverImage!);
        coverPath = coverFile.path;
      }

      return Book(
        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
        title: epub?.title ?? nameWithoutExt,
        author: epub?.author ?? 'Unknown',
        filePath: filePath,
        coverPath: coverPath,
        addedAt: DateTime.now(),
      );
    } catch (e) {
      // ignore: avoid_print
      print('EpubService createBookFromFile error: $e');
      return null;
    }
  }

  /// 从 HTML 内容中提取纯文本（用于不支持图片时的回退渲染）
  String extractTextFromHtml(String html) {
    var text = html.replaceAll(
        RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false, dotAll: true), '');
    text = text.replaceAll(
        RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true), '');
    text = text.replaceAll('&nbsp;', ' ');
    text = text.replaceAll('&amp;', '&');
    text = text.replaceAll('&lt;', '<');
    text = text.replaceAll('&gt;', '>');
    text = text.replaceAll('&quot;', '"');
    text = text.replaceAll('&#39;', "'");
    text = text.replaceAll('&apos;', "'");
    return text;
  }

  /// 将章节 HTML 转换成可在 WebView 中渲染的完整 HTML 页面
  /// - 内嵌图片会被转成 data URL
  /// - 应用了阅读友好的样式
  String buildReadableHtml(
    EpubChapter chapter,
    Map<String, EpubEmbeddedImage> images, {
    double fontSize = 18.0,
    double lineHeight = 1.8,
    String fontFamily = 'system-ui, -apple-system, "PingFang SC", "Microsoft YaHei", sans-serif',
  }) {
    // 提取 body 内的主要内容
    final bodyMatch =
        RegExp(r'<body[^>]*>([\s\S]*?)</body>', caseSensitive: false).firstMatch(chapter.content);
    String content = bodyMatch?.group(1) ?? chapter.content;

    // 如果没有 body 匹配到，则退化为纯提取文本的 HTML
    if (bodyMatch == null) {
      content = extractTextFromHtml(chapter.content)
          .split('\n')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .map((p) => '<p>$p</p>')
          .join('\n');
    }

    // 将 <img src="..."> 的 src 替换为 base64 data URI
    const quoteChars = '"\'';
    final imgPattern = RegExp(
      r'<img\s[^>]*src\s*=\s*[' + quoteChars + r']([^' + quoteChars + r']+)[' + quoteChars + r'][^>]*>',
      caseSensitive: false,
    );
    final srcPattern = RegExp(
      r'src\s*=\s*[' + quoteChars + r'][^' + quoteChars + r']+[' + quoteChars + r']',
      caseSensitive: false,
    );
    final buffer = StringBuffer();
    int lastEnd = 0;
    for (final match in imgPattern.allMatches(content)) {
      buffer.write(content.substring(lastEnd, match.start));
      final originalTag = match.group(0)!;
      final src = match.group(1) ?? '';
      final replacedSrc = _resolveImageSrc(src, images);
      final replacedTag = originalTag.replaceFirstMapped(
        srcPattern,
        (_) => 'src="$replacedSrc"',
      );
      buffer.write(replacedTag);
      lastEnd = match.end;
    }
    buffer.write(content.substring(lastEnd));
    content = buffer.toString();

    // 标题
    final titleText = chapter.title;

    return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=5.0">
<style>
* { box-sizing: border-box; }
html, body {
  margin: 0;
  padding: 0;
  background: #FAF8F5;
  color: #2A2A2E;
  font-family: $fontFamily;
  font-size: ${fontSize}px;
  line-height: $lineHeight;
  word-wrap: break-word;
  -webkit-text-size-adjust: none;
}
body { padding: 24px 20px 48px 20px; }
h1, h2, h3, h4 {
  font-weight: 700;
  color: #1A1A2E;
  line-height: 1.3;
  margin: 1.2em 0 0.6em 0;
}
h1 { font-size: ${(fontSize * 1.6).round()}px; }
h2 { font-size: ${(fontSize * 1.35).round()}px; }
h3 { font-size: ${(fontSize * 1.15).round()}px; }
p { margin: 0.6em 0; text-align: justify; text-indent: 0; }
img {
  display: block;
  max-width: 100%;
  height: auto;
  margin: 1.2em auto;
  border-radius: 6px;
  box-shadow: 0 2px 8px rgba(0,0,0,0.08);
}
blockquote {
  margin: 1em 0;
  padding: 0.6em 1em;
  border-left: 3px solid #3457D5;
  background: rgba(52, 87, 213, 0.06);
  color: #3A3A4A;
  font-style: italic;
}
a { color: #3457D5; text-decoration: none; pointer-events: none; }
hr { border: none; border-top: 1px solid #E5E7EB; margin: 1.6em 0; }
ul, ol { padding-left: 1.6em; }
li { margin: 0.3em 0; }
code, pre {
  font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  background: #F3F4F6;
  padding: 0.15em 0.3em;
  border-radius: 4px;
  font-size: 0.9em;
}
pre { padding: 0.8em 1em; overflow-x: auto; }
.chapter-title {
  font-size: ${(fontSize * 1.8).round()}px;
  font-weight: 700;
  color: #1A1A2E;
  text-align: center;
  margin: 0 0 24px 0;
  line-height: 1.3;
}
</style>
</head>
<body>
<div class="chapter-title">$titleText</div>
$content
</body>
</html>''';
  }

  String _resolveImageSrc(String src, Map<String, EpubEmbeddedImage> images) {
    if (src.startsWith('data:')) return src;
    if (src.startsWith('http://') || src.startsWith('https://')) return src;

    // 规范化路径：去除 URL query/fragment、去除 ../
    String clean = src.split('?').first.split('#').first;
    clean = clean.replaceAll('\\', '/');
    clean = clean.replaceAll('../', '');
    if (clean.startsWith('/')) clean = clean.substring(1);

    // 查找图像
    EpubEmbeddedImage? found;
    if (images.containsKey(clean)) {
      found = images[clean];
    } else {
      // 不区分大小写搜索
      final lowerKey = clean.toLowerCase();
      for (final key in images.keys) {
        if (key.toLowerCase() == lowerKey) {
          found = images[key];
          break;
        }
      }
      // 末尾文件名匹配
      if (found == null) {
        final baseName = clean.split('/').last.toLowerCase();
        for (final key in images.keys) {
          if (key.split('/').last.toLowerCase() == baseName) {
            found = images[key];
            break;
          }
        }
      }
    }

    if (found != null) {
      String mime = 'image/jpeg';
      final lowerName = found.name.toLowerCase();
      if (lowerName.endsWith('.png')) {
        mime = 'image/png';
      } else if (lowerName.endsWith('.gif')) {
        mime = 'image/gif';
      } else if (lowerName.endsWith('.webp')) {
        mime = 'image/webp';
      }
      final base64 = base64Encode(found.bytes);
      return 'data:$mime;base64,$base64';
    }
    return src; // 找不到的话返回原路径，图片会显示失败图标
  }
}
