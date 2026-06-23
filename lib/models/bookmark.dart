import 'dart:convert';

class Bookmark {
  final String id;
  final String title;
  final String url;
  final DateTime createdAt;
  final String folder;
  final bool offline;

  Bookmark({
    required this.id,
    required this.title,
    required this.url,
    required this.createdAt,
    this.folder = '默认',
    this.offline = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'url': url,
      'createdAt': createdAt.toIso8601String(),
      'folder': folder,
      'offline': offline,
    };
  }

  factory Bookmark.fromMap(Map<String, dynamic> map) {
    return Bookmark(
      id: map['id'] as String,
      title: map['title'] as String,
      url: map['url'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      folder: map['folder'] as String? ?? '默认',
      offline: map['offline'] as bool? ?? false,
    );
  }

  static String listToJson(List<Bookmark> bookmarks) {
    return jsonEncode(bookmarks.map((b) => b.toMap()).toList());
  }

  static List<Bookmark> listFromJson(String json) {
    final List<dynamic> list = jsonDecode(json) as List<dynamic>;
    return list.map((item) => Bookmark.fromMap(item as Map<String, dynamic>)).toList();
  }
}
