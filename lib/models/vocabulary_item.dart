import 'dart:convert';

class VocabularyItem {
  final String id;
  final String word;
  final String definition;
  final String? example;
  final String? sourceUrl;
  final String? sourceTitle;
  final DateTime createdAt;
  bool mastered;

  VocabularyItem({
    required this.id,
    required this.word,
    required this.definition,
    this.example,
    this.sourceUrl,
    this.sourceTitle,
    required this.createdAt,
    this.mastered = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'word': word,
      'definition': definition,
      'example': example,
      'sourceUrl': sourceUrl,
      'sourceTitle': sourceTitle,
      'createdAt': createdAt.toIso8601String(),
      'mastered': mastered,
    };
  }

  factory VocabularyItem.fromMap(Map<String, dynamic> map) {
    return VocabularyItem(
      id: map['id'] as String,
      word: map['word'] as String,
      definition: map['definition'] as String,
      example: map['example'] as String?,
      sourceUrl: map['sourceUrl'] as String?,
      sourceTitle: map['sourceTitle'] as String?,
      createdAt: DateTime.parse(map['createdAt'] as String),
      mastered: map['mastered'] as bool? ?? false,
    );
  }

  static String listToJson(List<VocabularyItem> items) {
    return jsonEncode(items.map((item) => item.toMap()).toList());
  }

  static List<VocabularyItem> listFromJson(String json) {
    final List<dynamic> list = jsonDecode(json) as List<dynamic>;
    return list.map((item) => VocabularyItem.fromMap(item as Map<String, dynamic>)).toList();
  }
}
