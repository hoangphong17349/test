import 'package:flutter/material.dart';

import 'doc_store.dart';

enum LinkAction { open, change, remove }

/// Gõ tới đâu gợi ý tới đó, chạm là chọn. Trả về đường dẫn file.
Future<String?> showLinkDialog(BuildContext context, List<String> files) =>
    showDialog<String>(
      context: context,
      builder: (_) => LinkDialog(files: files),
    );

class LinkDialog extends StatefulWidget {
  const LinkDialog({super.key, required this.files});

  final List<String> files;

  @override
  State<LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<LinkDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = fold(_query.trim());
    final found = [
      for (final f in widget.files)
        if (fold(f.substring(0, f.length - extension.length)).contains(query)) f
    ];
    return AlertDialog(
      title: const Text('Liên kết tài liệu'),
      content: SizedBox(
        width: double.maxFinite,
        height: 360,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(hintText: 'Gõ tên file'),
              onChanged: (v) => setState(() => _query = v),
              onSubmitted: (_) {
                if (found.isNotEmpty) Navigator.pop(context, found.first);
              },
            ),
            Expanded(
              child: found.isEmpty
                  ? const Center(child: Text('Không có file nào khớp'))
                  : ListView.builder(
                      itemCount: found.length,
                      itemBuilder: (_, i) {
                        final path = found[i];
                        final slash = path.lastIndexOf('/');
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(linkName(path)),
                          subtitle: slash < 0
                              ? null
                              : Text(path.substring(0, slash)),
                          onTap: () => Navigator.pop(context, path),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
      ],
    );
  }
}

/// Bảng hỏi khi chạm vào liên kết. [file] là null nếu không còn file đích.
Future<LinkAction?> showLinkSheet(
        BuildContext context, String link, String? file) =>
    showModalBottomSheet<LinkAction>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(file == null ? Icons.link_off : Icons.description),
              title: Text(linkName(file ?? link)),
              subtitle: Text(file ?? 'Không tìm thấy file này'),
            ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(sheet, LinkAction.remove),
                  child: const Text('Gỡ liên kết'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(sheet, LinkAction.change),
                  child: Text(file == null ? 'Chọn lại file' : 'Đổi file'),
                ),
                if (file != null)
                  FilledButton(
                    onPressed: () => Navigator.pop(sheet, LinkAction.open),
                    child: const Text('Mở'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
