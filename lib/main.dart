import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const EditorApp());

class Doc {
  Doc({required this.id, this.title = '', this.body = ''});

  factory Doc.fromJson(Map<String, dynamic> json) => Doc(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
      );

  final String id;
  String title;
  String body;

  String get displayTitle => title.trim().isEmpty ? 'Chưa đặt tên' : title;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'body': body};
}

class DocStore {
  static const _key = 'docs';

  Future<List<Doc>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Doc.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      // Dữ liệu hỏng: giữ một bản sao để không bị ghi đè mất.
      await prefs.setString('${_key}_backup', raw);
      return [];
    }
  }

  Future<void> save(List<Doc> docs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(docs.map((d) => d.toJson()).toList()));
  }
}

class EditorApp extends StatelessWidget {
  const EditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Soạn thảo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.blue),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _store = DocStore();
  List<Doc>? _docs;

  @override
  void initState() {
    super.initState();
    _store.load().then((docs) {
      if (mounted) setState(() => _docs = docs);
    });
  }

  Future<void> _open(Doc doc) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditorPage(doc: doc, onChanged: () => _store.save(_docs!)),
      ),
    );
    if (mounted) setState(() {});
  }

  void _create() {
    final doc = Doc(id: DateTime.now().microsecondsSinceEpoch.toString());
    _docs!.insert(0, doc);
    _store.save(_docs!);
    _open(doc);
  }

  Future<void> _delete(Doc doc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài liệu?'),
        content: Text(doc.displayTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _docs!.remove(doc));
    await _store.save(_docs!);
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    return Scaffold(
      appBar: AppBar(title: const Text('Tài liệu')),
      body: docs == null
          ? const Center(child: CircularProgressIndicator())
          : docs.isEmpty
              ? const Center(child: Text('Bấm + để tạo tài liệu mới'))
              : ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final doc = docs[i];
                    return ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(doc.displayTitle),
                      subtitle: Text(
                        doc.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(doc),
                      ),
                      onTap: () => _open(doc),
                    );
                  },
                ),
      floatingActionButton: docs == null
          ? null
          : FloatingActionButton(
              onPressed: _create,
              child: const Icon(Icons.add),
            ),
    );
  }
}

class EditorPage extends StatelessWidget {
  const EditorPage({super.key, required this.doc, required this.onChanged});

  final Doc doc;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextFormField(
          initialValue: doc.title,
          decoration: const InputDecoration(
            hintText: 'Chưa đặt tên',
            border: InputBorder.none,
          ),
          onChanged: (value) {
            doc.title = value;
            onChanged();
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: TextFormField(
            initialValue: doc.body,
            autofocus: true,
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              hintText: 'Bắt đầu nhập...',
              border: InputBorder.none,
            ),
            onChanged: (value) {
              doc.body = value;
              onChanged();
            },
          ),
        ),
      ),
    );
  }
}
