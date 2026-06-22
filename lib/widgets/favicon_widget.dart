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

  static const List<String> _sources = [
    'https://icon.horse/icon/{domain}',
    'https://www.google.com/s2/favicons?domain={domain}&sz=64',
    'https://favicon.im/{domain}',
  ];

  @override
  void initState() {
    super.initState();
    _findFavicon();
  }

  Future<void> _findFavicon() async {
    for (final template in _sources) {
      final url = template.replaceAll('{domain}', widget.domain);
      try {
        final response = await http.head(Uri.parse(url))
            .timeout(const Duration(seconds: 3));
        if (response.statusCode == 200) {
          if (mounted) {
            setState(() {
              _faviconUrl = url;
            });
          }
          return;
        }
      } catch (_) {}
    }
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
