import 'dart:convert';

class LocalDictionary {
  final String id;
  final String name;
  final String filePath;
  final String? mddPath;
  final String? cssPath;
  final DateTime addedAt;

  LocalDictionary({
    required this.id,
    required this.name,
    required this.filePath,
    this.mddPath,
    this.cssPath,
    required this.addedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'filePath': filePath,
      'mddPath': mddPath,
      'cssPath': cssPath,
      'addedAt': addedAt.toIso8601String(),
    };
  }

  factory LocalDictionary.fromJson(Map<String, dynamic> json) {
    return LocalDictionary(
      id: json['id'] as String,
      name: json['name'] as String,
      filePath: json['filePath'] as String,
      mddPath: json['mddPath'] as String?,
      cssPath: json['cssPath'] as String?,
      addedAt: DateTime.parse(json['addedAt'] as String),
    );
  }

  static String listToJson(List<LocalDictionary> list) {
    return jsonEncode(list.map((d) => d.toJson()).toList());
  }

  static List<LocalDictionary> listFromJson(String json) {
    final List<dynamic> data = jsonDecode(json) as List<dynamic>;
    return data.map((d) => LocalDictionary.fromJson(d as Map<String, dynamic>)).toList();
  }
}
