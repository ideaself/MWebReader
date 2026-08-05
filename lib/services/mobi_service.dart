import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import '../models/book.dart';

class MobiChapter {
  final String title;
  final String content;
  final String plainText;
  final int index;
  MobiChapter({required this.title, required this.content, required this.plainText, required this.index});
}

class MobiBookData {
  final String title;
  final String author;
  final List<MobiChapter> chapters;
  MobiBookData({required this.title, required this.author, required this.chapters});
}

class MobiService {
  static final MobiService _instance = MobiService._internal();
  factory MobiService() => _instance;
  MobiService._internal();

  Future<MobiBookData?> parseMobi(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return await Isolate.run(() => _parseBytes(bytes, filePath));
    } catch (e) {
      // ignore: avoid_print
      print('MobiService parseMobi error: $e');
      return null;
    }
  }

  Future<Book?> createBookFromFile(String filePath) async {
    try {
      final mobi = await parseMobi(filePath);
      if (mobi == null) return null;
      return Book(
        id: 'book_${DateTime.now().millisecondsSinceEpoch}',
        title: mobi.title,
        author: mobi.author,
        filePath: filePath,
        addedAt: DateTime.now(),
      );
    } catch (e) {
      // ignore: avoid_print
      print('MobiService createBookFromFile error: $e');
      return null;
    }
  }

  String buildHtmlFromMobi(
    MobiChapter chapter, {
    double fontSize = 18.0,
    double lineHeight = 1.8,
    String fontFamily = 'system-ui, -apple-system, "Ping Fang SC", "Microsoft YaHei", sans-serif',
  }) {
    return '''<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=5.0">
<style>
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; background: #FAF8F5; color: #2A2A2E; font-family: $fontFamily; font-size: ${fontSize}px; line-height: $lineHeight; word-wrap: break-word; -webkit-text-size-adjust: none; }
body { padding: 24px 20px 48px 20px; }
h1, h2, h3, h4 { font-weight: 700; color: #1A1A2E; line-height: 1.4; margin: 1.2em 0 0.6em 0; text-align: center; }
h1 { font-size: ${(fontSize * 1.6).round()}px; }
h2 { font-size: ${(fontSize * 1.35).round()}px; }
h3 { font-size: ${(fontSize * 1.2).round()}px; }
p { margin: 0.8em 0; text-align: justify; }
div { display: block; }
span { display: inline; }
img, .mobi-img { display: block; max-width: 100%; height: auto; margin: 1.5em auto; border-radius: 6px; box-shadow: 0 2px 12px rgba(0,0,0,0.08); }
.mobi-img-missing { display: none !important; }
blockquote { margin: 1em 0; padding: 0.6em 1em; border-left: 3px solid #3457D5; background: rgba(52,87,213,0.06); color: #3A3A4A; font-style: italic; }
.chapter-title { font-size: ${(fontSize * 1.8).round()}px; font-weight: 700; color: #1A1A2E; text-align: center; margin: 0 0 24px 0; line-height: 1.3; }
</style>
</head>
<body>
<div class="chapter-title">${chapter.title}</div>
${chapter.content}
</body>
</html>''';
  }
}

// ================================================================
// 暴力解析：遍历所有 record，收集所有文本内容
// ================================================================

MobiBookData? _parseBytes(Uint8List bytes, String filePath) {
  try {
    if (bytes.length < 78) return null;

    // 1) 读取 record 偏移表
    final recordCount = _readUInt16BE(bytes, 76);
    if (recordCount <= 0 || recordCount > 65535) return null;

    final offsets = <int>[];
    for (int i = 0; i < recordCount; i++) {
      final pos = 78 + (i * 8);
      if (pos + 4 > bytes.length) break;
      offsets.add(_readUInt32BE(bytes, pos));
    }
    if (offsets.isEmpty) return null;

    // 2) 提取所有 record
    final records = <Uint8List>[];
    for (int i = 0; i < offsets.length; i++) {
      final start = offsets[i];
      final end = (i + 1 < offsets.length) ? offsets[i + 1] : bytes.length;
      if (start < bytes.length && end > start) {
        records.add(bytes.sublist(start, end.clamp(0, bytes.length)));
      }
    }
    if (records.isEmpty) return null;

    // 3) 解析 record 0 获取元数据
    String title = filePath.split('/').last.replaceAll(RegExp(r'\.(mobi|azw|azw3)$', caseSensitive: false), '');
    String author = 'Unknown';

    if (records.isNotEmpty && records[0].length >= 20) {
      final r0 = records[0];
      final identifier = _readString(r0, 16, 4);
      if (identifier == 'MOBI') {
        // 标题
        if (r0.length > 88) {
          final titleOff = _readUInt32BE(r0, 84);
          final titleLen = _readUInt32BE(r0, 88);
          if (titleOff > 0 && titleLen > 0 && titleOff + titleLen <= r0.length) {
            try {
              final t = utf8.decode(
                  r0.sublist(titleOff, titleOff + titleLen),
                  allowMalformed: true).replaceAll('\x00', '').trim();
              if (t.isNotEmpty) title = t;
            } catch (_) {}
          }
        }

        // EXTH 中的作者和标题
        final headerLen = _readUInt32BE(r0, 20);
        final exthFlag = _readUInt32BE(r0, 128);
        if ((exthFlag & 0x40) != 0 && headerLen + 16 < r0.length) {
          final exthStart = 16 + headerLen;
          if (exthStart + 12 <= r0.length && _readString(r0, exthStart, 4) == 'EXTH') {
            final exthCount = _readUInt32BE(r0, exthStart + 8);
            int pos = exthStart + 12;
            for (int i = 0; i < exthCount && pos + 8 <= r0.length; i++) {
              final type = _readUInt32BE(r0, pos);
              final len = _readUInt32BE(r0, pos + 4);
              if (len < 8 || pos + len > r0.length) break;
              final data = r0.sublist(pos + 8, pos + len);
              final str = utf8.decode(data, allowMalformed: true).replaceAll('\x00', '').trim();
              if (type == 100 && str.isNotEmpty) author = str;
              if (type == 106 && str.isNotEmpty) title = str;
              pos += len;
            }
          }
        }
      }
    }

    // 4) 暴力遍历所有 record，收集文本和图片
    final textParts = <String>[];
    final imgBytesList = <Uint8List>[];

    // 控制 record 列表
    const controlRecords = {'FLIS', 'FCIS', 'INDX', 'EOF ', 'SRCS', 'CRES',
                           'DATP', 'FONT', 'AUDI', 'VIDE', 'RESC'};

    for (int i = 0; i < records.length && i < 4000; i++) {
      final rec = records[i];
      if (rec.length < 2) continue;

      // 跳过非常小的记录（通常是控制数据）
      if (rec.length < 8) continue;

      // 跳过控制记录
      final startStr = rec.length >= 4 ? _readString(rec, 0, 4) : '';
      if (controlRecords.contains(startStr)) continue;

      // 尝试识别图片
      Uint8List? img = _tryImage(rec);
      if (img != null) {
        if (img.length <= 1024 * 1024 && imgBytesList.length < 200) {
          imgBytesList.add(img);
        }
        continue;
      }

      // 尝试解码为文本
      String? text = _tryDecodeText(rec);
      if (text == null) continue;

      // 过滤掉太短或不可打印字符太多的记录
      final printableRatio = _calcPrintableRatio(rec);
      if (text.length < 30 && printableRatio < 0.7) continue;

      text = _cleanupText(text);
      if (text.trim().isEmpty) continue;

      textParts.add(text);
    }

    // 5) 如果没有找到文本，尝试读取文件头部的文本（某些 MOBI 直接在开头存储）
    if (textParts.isEmpty) {
      // 尝试直接从文件开头读取文本（跳过 PalmDB header）
      final textStart = 78 + (recordCount * 8);
      if (textStart < bytes.length) {
        final fileText = bytes.sublist(textStart);
        String? text = _tryDecodeText(fileText);
        if (text != null && text.length > 50) {
          textParts.add(_cleanupText(text));
        }
      }
    }

    // 6) 如果还是没有文本，返回错误
    if (textParts.isEmpty) {
      return MobiBookData(
        title: title,
        author: author,
        chapters: [MobiChapter(
          title: title,
          content: '<p>无法解析此 MOBI 文件。请尝试转换为 EPUB 格式后再导入。</p>',
          plainText: '',
          index: 0,
        )],
      );
    }

    // 7) 构建图片 data URL
    final imgDataUrls = <String>[];
    for (final imgBytes in imgBytesList) {
      if (imgBytes.length > 1024 * 1024) continue;
      final mime = _guessMime(imgBytes);
      imgDataUrls.add('data:$mime;base64,${base64Encode(imgBytes)}');
    }

    // 8) 合并文本并处理图片引用
    final combinedHtml = textParts.join('\n');
    final processedHtml = _resolveImages(combinedHtml, imgDataUrls);

    // 9) 分章节
    final chapters = <MobiChapter>[];
    for (final seg in _splitByParagraph(processedHtml, 4000, 9000)) {
      chapters.add(MobiChapter(
        title: '第 ${chapters.length + 1} 章',
        content: seg,
        plainText: _stripHtml(seg),
        index: chapters.length,
      ));
    }

    if (chapters.isEmpty) {
      chapters.add(MobiChapter(
        title: title,
        content: '<p>没有可解析的文本内容</p>',
        plainText: '',
        index: 0,
      ));
    }

    return MobiBookData(title: title, author: author, chapters: chapters);
  } catch (e) {
    // ignore: avoid_print
    print('MobiService _parseBytes fatal: $e');
    return null;
  }
}

/// 尝试解码文本（支持多种编码）
String? _tryDecodeText(Uint8List bytes) {
  // 首先尝试 UTF-8
  try {
    return utf8.decode(bytes);
  } catch (_) {}

  // 尝试 CP1252 / Latin-1（旧版 MOBI 常用）
  try {
    return String.fromCharCodes(bytes);
  } catch (_) {}

  // 尝试 UTF-16BE
  try {
    if (bytes.length >= 2) {
      final codes = <int>[];
      for (int i = 0; i < bytes.length - 1; i += 2) {
        codes.add((bytes[i] << 8) | bytes[i + 1]);
      }
      return String.fromCharCodes(codes);
    }
  } catch (_) {}

  return null;
}

/// 计算可打印字符比例
double _calcPrintableRatio(Uint8List bytes) {
  if (bytes.isEmpty) return 0.0;
  int printable = 0;
  final checkLen = bytes.length > 200 ? 200 : bytes.length;
  for (int i = 0; i < checkLen; i++) {
    final b = bytes[i];
    if ((b >= 0x20 && b < 0x7F) || b == 0x0A || b == 0x0D ||
        b == 0x09 || b >= 0x80) {
      printable++;
    }
  }
  return printable / checkLen;
}

/// 检查是否为图片
Uint8List? _tryImage(Uint8List rec) {
  if (rec.length < 16) return null;
  if (_isImageMagic(rec, 0)) return rec;
  if (rec.length >= 5 && _isImageMagic(rec, 1)) {
    return Uint8List.sublistView(rec, 1);
  }
  return null;
}

bool _isImageMagic(Uint8List rec, int offset) {
  if (offset + 3 >= rec.length) return false;
  // JPEG
  if (rec[offset] == 0xFF && rec[offset + 1] == 0xD8 && rec[offset + 2] == 0xFF) {
    return true;
  }
  // PNG
  if (rec[offset] == 0x89 && rec[offset + 1] == 0x50 &&
      rec[offset + 2] == 0x4E && rec[offset + 3] == 0x47) {
    return true;
  }
  // GIF
  if (rec[offset] == 0x47 && rec[offset + 1] == 0x49 &&
      rec[offset + 2] == 0x46 && rec[offset + 3] == 0x38) {
    return true;
  }
  return false;
}

String _guessMime(Uint8List bytes) {
  if (bytes.length < 4) return 'image/jpeg';
  if (bytes[0] == 0xFF && bytes[1] == 0xD8) return 'image/jpeg';
  if (bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E) return 'image/png';
  if (bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) return 'image/gif';
  return 'image/jpeg';
}

String _cleanupText(String text) {
  return text
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n')
      .trim();
}

String _resolveImages(String html, List<String> imgDataUrls) {
  if (imgDataUrls.isEmpty) return html;

  // 处理 <img src="...">
  final imgSrcPattern = r'''<img\b([^>]*?)src\s*=\s*["']([^"']+)["']([^>]*)>''';
  String result = html.replaceAllMapped(
    RegExp(imgSrcPattern, caseSensitive: false),
    (m) {
      final src = (m.group(2) ?? '').trim();
      final rest = m.group(1) ?? '';
      final after = m.group(3) ?? '';
      final dataUrl = _matchImageSrc(src, imgDataUrls);
      if (dataUrl != null) {
        return '<img $rest src="$dataUrl"$after class="mobi-img" alt=""/>';
      }
      return '<img $rest src=""$after class="mobi-img-missing" alt="$src"/>';
    },
  );

  // 处理 <img recindex="N">
  final recIdxPattern = r'''<img\b([^>]*?)recindex\s*=\s*["']?(\d+)["']?([^>]*)>''';
  result = result.replaceAllMapped(
    RegExp(recIdxPattern, caseSensitive: false),
    (m) {
      final idx = int.tryParse(m.group(2) ?? '');
      final rest = m.group(1) ?? '';
      final after = m.group(3) ?? '';
      if (idx != null && idx >= 1 && idx <= imgDataUrls.length) {
        return '<img $rest src="${imgDataUrls[idx - 1]}"$after class="mobi-img" alt=""/>';
      }
      return '<img $rest src=""$after class="mobi-img-missing" alt=""/>';
    },
  );

  return result;
}

String? _matchImageSrc(String src, List<String> urls) {
  if (src.isEmpty || urls.isEmpty) return null;
  final pureNum = int.tryParse(src);
  if (pureNum != null && pureNum >= 1 && pureNum <= urls.length) {
    return urls[pureNum - 1];
  }
  final firstNumMatch = RegExp(r'\d+').firstMatch(src);
  if (firstNumMatch != null) {
    final n = int.tryParse(firstNumMatch.group(0) ?? '');
    if (n != null && n >= 1 && n <= urls.length) return urls[n - 1];
  }
  return urls.first;
}

List<String> _splitByParagraph(String html, int minLen, int hardLimit) {
  final result = <String>[];
  if (html.length <= minLen) return [html];
  int start = 0;
  while (start < html.length) {
    final idealEnd = start + minLen;
    if (idealEnd >= html.length) {
      result.add(html.substring(start).trim());
      break;
    }
    final limit = (start + hardLimit).clamp(0, html.length);
    int bestEnd = idealEnd;
    for (final tag in ['</p>', '</P>', '</div>', '</DIV>',
                       '</h1>', '</h2>', '</h3>', '</h4>',
                       '</BLOCKQUOTE>']) {
      final idx = html.indexOf(tag, idealEnd);
      if (idx > 0 && idx < limit && idx >= bestEnd) {
        bestEnd = idx + tag.length;
      }
    }
    if (bestEnd == idealEnd) {
      for (final br in ['<br/>', '<br />', '\n\n']) {
        final idx = html.indexOf(br, idealEnd);
        if (idx > 0 && idx < limit) {
          bestEnd = idx + br.length;
          break;
        }
      }
    }
    if (bestEnd == idealEnd) {
      final idx = html.lastIndexOf('\n', limit);
      if (idx > start + minLen ~/ 2) bestEnd = idx;
    }
    final chunk = html.substring(start, bestEnd).trim();
    if (chunk.isNotEmpty) result.add(chunk);
    start = bestEnd;
  }
  return result;
}

String _stripHtml(String html) {
  var text = html
      .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?</script>'), '')
      .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>'), '')
      .replaceAll(RegExp(r'<img[^>]*>', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'</div>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<h[1-6][^>]*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ');
  return text.trim();
}

int _readUInt16BE(Uint8List bytes, int offset) {
  if (offset + 2 > bytes.length) return 0;
  return (bytes[offset] << 8) | bytes[offset + 1];
}

int _readUInt32BE(Uint8List bytes, int offset) {
  if (offset + 4 > bytes.length) return 0;
  return (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];
}

String _readString(Uint8List bytes, int offset, int length) {
  if (offset + length > bytes.length) length = bytes.length - offset;
  if (length <= 0) return '';
  final sb = StringBuffer();
  for (int i = 0; i < length; i++) {
    final byte = bytes[offset + i];
    if (byte >= 0x20 && byte < 0x7F) {
      sb.writeCharCode(byte);
    } else if (byte == 0) {
      break;
    }
  }
  return sb.toString();
}
