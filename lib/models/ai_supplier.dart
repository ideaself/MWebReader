import 'dart:convert';

class AISupplier {
  final String id;
  String name;
  String protocol; // 'http' / 'https'
  String host; // API 地址（不含协议），如 api.deepseek.com/v1
  String apiKey;
  String model;
  List<String> models;
  bool isDefault;

  AISupplier({
    required this.id,
    required this.name,
    this.protocol = 'https',
    this.host = '',
    this.apiKey = '',
    this.model = '',
    List<String>? models,
    this.isDefault = false,
  }) : models = models ?? [];

  String get baseUrl => '$protocol://${host.replaceAll(RegExp(r'/+$'), '')}';
  String get chatUrl => '$baseUrl/chat/completions';
  String get modelsUrl => '$baseUrl/models';
  String get displayModel => model.isEmpty ? 'deepseek-chat' : model;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'protocol': protocol,
      'host': host,
      'apiKey': apiKey,
      'model': model,
      'models': models,
      'isDefault': isDefault,
    };
  }

  factory AISupplier.fromMap(Map<String, dynamic> map) {
    return AISupplier(
      id: map['id'] as String,
      name: map['name'] as String,
      protocol: (map['protocol'] as String?) ?? 'https',
      host: (map['host'] as String?) ?? '',
      apiKey: (map['apiKey'] as String?) ?? '',
      model: (map['model'] as String?) ?? '',
      models: ((map['models'] as List?) ?? []).map((m) => m as String).toList(),
      isDefault: (map['isDefault'] as bool?) ?? false,
    );
  }

  static AISupplier deepSeekDefault({
    String apiKey = '',
    String model = '',
    List<String>? models,
  }) {
    return AISupplier(
      id: 'deepseek',
      name: 'DeepSeek',
      host: 'api.deepseek.com/v1',
      apiKey: apiKey,
      model: model,
      models: models,
      isDefault: true,
    );
  }

  static String listToJson(List<AISupplier> items) {
    return jsonEncode(items.map((s) => s.toMap()).toList());
  }

  static List<AISupplier> listFromJson(String json) {
    final List<dynamic> list = jsonDecode(json) as List<dynamic>;
    return list.map((item) => AISupplier.fromMap(item as Map<String, dynamic>)).toList();
  }
}
