import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drive_sync.dart';
import 'fast_scroll.dart';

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
      for (final doc in docs) {
        _send(doc);
      }
    });
  }

  Future<void> _send(Doc doc) =>
      sendToDrive(doc.id, doc.title, doc.toDocument().toDelta().toJson());

  Future<void> _open(Doc doc) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditorPage(doc: doc, onChanged: () => _store.save(_docs!)),
      ),
    );
    await _send(doc);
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
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _editorKey = GlobalKey<EditorState>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _controller = QuillController(
      document: widget.doc.toDocument(),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _lifecycle = AppLifecycleListener(
      onPause: () => sendToDrive(widget.doc.id, widget.doc.title,
          _controller.document.toDelta().toJson()),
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
    _lifecycle.dispose();
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Các tiêu đề và vị trí cuộn tương ứng.
  List<ScrollStop> _headingStops() {
    final editor = _editorKey.currentState?.renderEditor;
    if (editor == null) return const [];
    final viewport = RenderAbstractViewport.of(editor);
    final stops = [
      for (final h in findHeadings(_controller.document.toDelta().toJson()))
        ScrollStop(
          viewport
              .getOffsetToReveal(editor, 0,
                  rect: editor
                      .getLocalRectForCaret(TextPosition(offset: h.offset)))
              .offset
              .clamp(0.0, _scroll.position.maxScrollExtent),
          h.level,
          h.text,
        ),
    ];
    // Vẫn về được đầu trang nếu có nội dung trước tiêu đề đầu tiên.
    if (stops.isNotEmpty && stops.first.pixels > 40) {
      stops.insert(0, const ScrollStop(0, 1, 'Đầu trang'));
    }
    return stops;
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

  Future<void> _insertFormula() async {
    final selection = _controller.selection;
    final tex = await showFormulaDialog(context);
    if (tex == null || !mounted) return;
    _controller.replaceText(
        selection.start,
        selection.end - selection.start,
        BlockEmbed('latex', tex),
        TextSelection.collapsed(offset: selection.start + 1));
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
              child: FastScroller(
                controller: _scroll,
                stops: _headingStops,
                child: QuillEditor.basic(
                  controller: _controller,
                  scrollController: _scroll,
                  focusNode: _focus,
                  config: QuillEditorConfig(
                    editorKey: _editorKey,
                    autoFocus: true,
                    expands: true,
                    padding: const EdgeInsets.all(16),
                    placeholder: 'Bắt đầu nhập...',
                    embedBuilders: const [DividerBuilder(), LatexBuilder()],
                  ),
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
                  QuillToolbarCustomButtonOptions(
                    icon: const Icon(Icons.functions),
                    tooltip: 'Công thức LaTeX',
                    onPressed: _insertFormula,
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

Widget formulaView(String tex, {TextStyle? style}) => Math.tex(
      tex,
      textStyle: style,
      onErrorFallback: (_) => Text('Công thức chưa đúng: $tex',
          style: const TextStyle(color: Colors.red)),
    );

/// Trả về công thức người dùng nhập, hoặc null nếu hủy hay để trống.
Future<String?> showFormulaDialog(BuildContext context,
    [String initial = '']) async {
  final result = await showDialog<String>(
    context: context,
    builder: (_) => FormulaDialog(initial: initial),
  );
  // Bỏ dấu $ nếu người dùng dán cả vào.
  final tex = result?.replaceAll(RegExp(r'^[\s$]+|[\s$]+$'), '');
  return tex == null || tex.isEmpty ? null : tex;
}

class FormulaDialog extends StatefulWidget {
  const FormulaDialog({super.key, required this.initial});

  final String initial;

  @override
  State<FormulaDialog> createState() => _FormulaDialogState();
}

class _FormulaDialogState extends State<FormulaDialog> {
  late final _input = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Công thức LaTeX'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _input,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            maxLines: null,
            decoration: const InputDecoration(hintText: r'\frac{a}{b}'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: formulaView(_input.text),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _input.text),
          child: const Text('Chèn'),
        ),
      ],
    );
  }
}

/// Công thức nằm cùng dòng với chữ, chạm vào để sửa.
class LatexBuilder extends EmbedBuilder {
  const LatexBuilder();

  @override
  String get key => 'latex';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final tex = embedContext.node.value.data as String;
    return GestureDetector(
      onTap: () async {
        final offset = embedContext.node.documentOffset;
        final updated = await showFormulaDialog(context, tex);
        if (updated == null) return;
        embedContext.controller.replaceText(
            offset,
            1,
            BlockEmbed('latex', updated),
            TextSelection.collapsed(offset: offset + 1));
      },
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: formulaView(tex, style: embedContext.textStyle),
      ),
    );
  }
}
