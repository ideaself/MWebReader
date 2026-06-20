import 'dart:convert';

class HistoryItem {
  final String id;
  final String title;
  final String url;
  final DateTime visitedAt;

  HistoryItem({
    required this.id,
    required this.title,
    required this.url,
    required this.visitedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'url': url,
      'visitedAt': visitedAt.toIso8601String(),
    };
  }

  factory HistoryItem.fromMap(Map<String, dynamic> map) {
    return HistoryItem(
      id: map['id'] as String,
      title: map['title'] as String,
      url: map['url'] as String,
      visitedAt: DateTime.parse(map['visitedAt'] as String),
    );
  }

  static String listToJson(List<HistoryItem> items) {
    return jsonEncode(items.map((b) => b.toMap()).toList());
  }

  static List<HistoryItem> listFromJson(String json) {
    final List<dynamic> list = jsonDecode(json) as List<dynamic>;
    return list.map((item) => HistoryItem.fromMap(item as Map<String, dynamic>)).toList();
  }
}
