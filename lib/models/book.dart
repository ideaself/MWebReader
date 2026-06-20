import 'dart:convert';

class Book {
  final String id;
  final String title;
  final String author;
  final String filePath;
  final String coverPath;
  final DateTime addedAt;
  final int? lastChapter;
  final double? lastPosition;

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.filePath,
    this.coverPath = '',
    required this.addedAt,
    this.lastChapter,
    this.lastPosition,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'filePath': filePath,
      'coverPath': coverPath,
      'addedAt': addedAt.toIso8601String(),
      'lastChapter': lastChapter,
      'lastPosition': lastPosition,
    };
  }

  factory Book.fromMap(Map<String, dynamic> map) {
    return Book(
      id: map['id'] as String,
      title: map['title'] as String,
      author: map['author'] as String,
      filePath: map['filePath'] as String,
      coverPath: map['coverPath'] as String? ?? '',
      addedAt: DateTime.parse(map['addedAt'] as String),
      lastChapter: map['lastChapter'] as int?,
      lastPosition: map['lastPosition'] as double?,
    );
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? filePath,
    String? coverPath,
    DateTime? addedAt,
    int? lastChapter,
    double? lastPosition,
  }) {
    return Book(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      filePath: filePath ?? this.filePath,
      coverPath: coverPath ?? this.coverPath,
      addedAt: addedAt ?? this.addedAt,
      lastChapter: lastChapter ?? this.lastChapter,
      lastPosition: lastPosition ?? this.lastPosition,
    );
  }

  static String listToJson(List<Book> books) {
    return jsonEncode(books.map((b) => b.toMap()).toList());
  }

  static List<Book> listFromJson(String json) {
    final List<dynamic> list = jsonDecode(json) as List<dynamic>;
    return list.map((item) => Book.fromMap(item as Map<String, dynamic>)).toList();
  }
}
