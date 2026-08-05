import 'package:flutter/material.dart';
import 'dart:math';
import '../models/bookmark.dart';

class AddBookmarkDialog extends StatefulWidget {
  final String? initialFolder;
  final List<String> existingFolders;
  
  const AddBookmarkDialog({
    super.key,
    this.initialFolder,
    this.existingFolders = const [],
  });

  @override
  State<AddBookmarkDialog> createState() => _AddBookmarkDialogState();
}

class _AddBookmarkDialogState extends State<AddBookmarkDialog> {
  final _titleController = TextEditingController();
  final _urlController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  String _selectedFolder = '默认';

  @override
  void initState() {
    super.initState();
    _selectedFolder = widget.initialFolder ?? '默认';
  }

  String _normalizeUrl(String url) {
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      return 'https://$url';
    }
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final allFolders = ['默认', ...widget.existingFolders.where((f) => f != '默认')];
    
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '添加收藏',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  hintText: '例如：BBC News',
                  labelText: '名称',
                  labelStyle: const TextStyle(color: Color(0xFF3457D5)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF3457D5)),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '请输入名称';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _urlController,
                decoration: InputDecoration(
                  hintText: 'https://www.bbc.com',
                  labelText: '网址',
                  labelStyle: const TextStyle(color: Color(0xFF3457D5)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF3457D5)),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '请输入网址';
                  return null;
                },
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: allFolders.contains(_selectedFolder) ? _selectedFolder : '默认',
                decoration: InputDecoration(
                  labelText: '分组',
                  labelStyle: const TextStyle(color: Color(0xFF3457D5)),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFF3457D5)),
                  ),
                ),
                items: [
                  ...allFolders.map((f) {
                    return DropdownMenuItem(value: f, child: Text(f));
                  }),
                  const DropdownMenuItem(
                    value: '__new_folder__',
                    child: Row(
                      children: [
                        Icon(Icons.add, size: 18, color: Color(0xFF3457D5)),
                        SizedBox(width: 8),
                        Text('新建分组...', style: TextStyle(color: Color(0xFF3457D5))),
                      ],
                    ),
                  ),
                ],
                onChanged: (v) async {
                  if (v == '__new_folder__') {
                    final newFolder = await _showNewFolderDialog();
                    if (newFolder != null && newFolder.isNotEmpty) {
                      setState(() => _selectedFolder = newFolder);
                    }
                  } else if (v != null) {
                    setState(() => _selectedFolder = v);
                  }
                },
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        '取消',
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        if (_formKey.currentState?.validate() ?? false) {
                          final bookmark = Bookmark(
                            id: 'bkmk_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000)}',
                            title: _titleController.text.trim(),
                            url: _normalizeUrl(_urlController.text.trim()),
                            createdAt: DateTime.now(),
                            folder: _selectedFolder,
                          );
                          Navigator.of(context).pop(bookmark);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3457D5),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        '添加',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<String?> _showNewFolderDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('新建分组'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: '输入分组名称',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop(controller.text.trim());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3457D5),
            ),
            child: const Text('确定', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
