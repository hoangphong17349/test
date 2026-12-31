import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const EditorApp());

class Doc {
  Doc({required this.id, this.title = '', this.body = '', this.content});

  factory Doc.fromJson(Map<String, dynamic> json) => Doc(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        content: json['content'] as List<dynamic>?,
      );

  final String id;
  String title;

  /// Chữ thuần, dùng để xem trước ở danh sách.
  String body;

  /// Nội dung kèm định dạng (Delta của Quill). Bản cũ chưa có trường này.
  List<dynamic>? content;

  String get displayTitle => title.trim().isEmpty ? 'Chưa đặt tên' : title;

  Document toDocument() {
    final ops = content ??
        [
          {'insert': '$body\n'}
        ];
    try {
      return Document.fromJson(ops);
    } catch (_) {
      return Document()..insert(0, body);
    }
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'body': body, 'content': content};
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
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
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

class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.doc, required this.onChanged});

  final Doc doc;
  final VoidCallback onChanged;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final QuillController _controller;

  @override
  void initState() {
    super.initState();
    _controller = QuillController(
      document: widget.doc.toDocument(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _controller.document.changes.listen((_) {
      final document = _controller.document;
      widget.doc.content = document.toDelta().toJson();
      widget.doc.body =
          document.toPlainText().replaceAll('\uFFFC', '').trim();
      widget.onChanged();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _insertDivider() {
    final selection = _controller.selection;
    var index = selection.start;
    final text = _controller.document.toPlainText();
    // Đường kẻ phải nằm riêng một dòng.
    if (index > 0 && text[index - 1] != '\n') {
      _controller.replaceText(index, selection.end - index, '\n',
          TextSelection.collapsed(offset: index + 1));
      index++;
    } else if (!selection.isCollapsed) {
      _controller.replaceText(index, selection.end - index, '',
          TextSelection.collapsed(offset: index));
    }
    _controller.replaceText(index, 0, const BlockEmbed('divider', 'hr'),
        TextSelection.collapsed(offset: index + 1));
    _controller.replaceText(
        index + 1, 0, '\n', TextSelection.collapsed(offset: index + 2));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextFormField(
          initialValue: widget.doc.title,
          decoration: const InputDecoration(
            hintText: 'Chưa đặt tên',
            border: InputBorder.none,
          ),
          onChanged: (value) {
            widget.doc.title = value;
            widget.onChanged();
          },
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: QuillEditor.basic(
                controller: _controller,
                config: const QuillEditorConfig(
                  autoFocus: true,
                  expands: true,
                  padding: EdgeInsets.all(16),
                  placeholder: 'Bắt đầu nhập...',
                  embedBuilders: [DividerBuilder()],
                ),
              ),
            ),
            const Divider(height: 1),
            QuillSimpleToolbar(
              controller: _controller,
              config: QuillSimpleToolbarConfig(
                showDividers: false,
                showFontFamily: false,
                showFontSize: false,
                showInlineCode: false,
                showBackgroundColorButton: false,
                showClearFormat: false,
                showListNumbers: false,
                showListBullets: false,
                showListCheck: false,
                showCodeBlock: false,
                showQuote: false,
                showIndent: false,
                showLink: false,
                showUndo: false,
                showRedo: false,
                showSearchButton: false,
                showSubscript: false,
                showSuperscript: false,
                customButtons: [
                  QuillToolbarCustomButtonOptions(
                    icon: const Icon(Icons.horizontal_rule),
                    tooltip: 'Đường kẻ ngang',
                    onPressed: _insertDivider,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DividerBuilder extends EmbedBuilder {
  const DividerBuilder();

  @override
  String get key => 'divider';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      const Divider(thickness: 1);
}
