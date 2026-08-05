import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class FaviconWidget extends StatefulWidget {
  final String domain;
  final double size;
  final Color fallbackColor;
  final String fallbackText;

  const FaviconWidget({
    super.key,
    required this.domain,
    required this.size,
    required this.fallbackColor,
    required this.fallbackText,
  });

  @override
  State<FaviconWidget> createState() => _FaviconWidgetState();
}

class _FaviconWidgetState extends State<FaviconWidget> {
  String? _faviconUrl;

  // 进程内缓存：domain -> 探测到的图标 URL（null 表示已探测但无结果，避免重复请求）
  static final Map<String, String?> _cache = {};

  static const List<String> _sources = [
    'https://icon.horse/icon/{domain}',
    'https://www.google.com/s2/favicons?domain={domain}&sz=64',
    'https://favicon.im/{domain}',
  ];

  @override
  void initState() {
    super.initState();
    final cached = _cache[widget.domain];
    if (cached != null) {
      _faviconUrl = cached;
    } else {
      _findFavicon();
    }
  }

  Future<void> _findFavicon() async {
    for (final template in _sources) {
      final url = template.replaceAll('{domain}', widget.domain);
      try {
        final response = await http.head(Uri.parse(url))
            .timeout(const Duration(seconds: 3));
        if (response.statusCode == 200) {
          _cache[widget.domain] = url;
          if (mounted) {
            setState(() {
              _faviconUrl = url;
            });
          }
          return;
        }
      } catch (_) {}
    }
    _cache[widget.domain] = null;
  }

  @override
  Widget build(BuildContext context) {
    if (_faviconUrl != null) {
      return Image.network(
        _faviconUrl!,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildFallback(),
      );
    }
    return _buildFallback();
  }

  Widget _buildFallback() {
    return Center(
      child: Text(
        widget.fallbackText,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: widget.size * 0.5,
        ),
      ),
    );
  }
}
