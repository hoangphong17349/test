import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_quill/flutter_quill.dart';

import 'doc_store.dart';
import 'fast_scroll.dart';

export 'doc_store.dart';

final _messenger = GlobalKey<ScaffoldMessengerState>();

void main() => runApp(const EditorApp());

class EditorApp extends StatelessWidget {
  const EditorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Soạn thảo',
      scaffoldMessengerKey: _messenger,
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
  final _store = DocStore(
    onError: (m) => _messenger.currentState
        ?.showSnackBar(SnackBar(content: Text(m))),
  );
  late final AppLifecycleListener _lifecycle;
  List<Doc>? _docs;
  bool _needsFolder = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Tải lại danh sách và mở file mà Drive yêu cầu (nếu có).
  Future<void> _refresh() async {
    try {
      if (!await _store.hasFolder()) {
        if (mounted) setState(() => _needsFolder = true);
        return;
      }
      final launch = await _store.takeLaunchFile();
      if (!mounted) return;
      // Đang soạn mà không có file mới cần mở thì để yên.
      if (_editing && launch == null) return;
      if (_editing) {
        await _store.flush();
        if (!mounted) return;
        Navigator.popUntil(context, (route) => route.isFirst);
      }
      await _store.migrate();
      final docs = await _store.load();
      if (!mounted) return;
      setState(() {
        _docs = docs;
        _needsFolder = false;
      });
      if (launch == null) return;
      // File Drive yêu cầu có thể không nằm trong danh sách gần đây.
      final found = await _store.open(launch);
      if (!mounted) return;
      if (found == null) {
        _messenger.currentState?.showSnackBar(SnackBar(
            content: Text('Không thấy $launch. Hai app cần chọn cùng thư mục.')));
      } else {
        await _open(found);
      }
    } on PlatformException catch (e) {
      // Thư mục bị xóa hoặc mất quyền: cho chọn lại.
      if (mounted) setState(() => _needsFolder = true);
      _messenger.currentState
          ?.showSnackBar(SnackBar(content: Text('Lỗi thư mục: ${e.message}')));
    }
  }

  Future<void> _pickFolder() async {
    if (await _store.pickFolder()) await _refresh();
  }

  Future<void> _open(Doc doc) async {
    _editing = true;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditorPage(
          doc: doc,
          onChanged: () => _store.schedule(doc),
          onPause: _store.flush,
        ),
      ),
    );
    _editing = false;
    await _store.flush();
    if (doc.file != null) await _store.remember(doc.file!);
    final docs = await _store.load();
    if (mounted) setState(() => _docs = docs);
  }

  void _create() {
    final doc = Doc();
    _docs!.insert(0, doc);
    _store.schedule(doc);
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
    try {
      await _store.delete(doc);
    } on PlatformException catch (e) {
      _messenger.currentState
          ?.showSnackBar(SnackBar(content: Text('Không xóa được: ${e.message}')));
      return;
    }
    if (mounted) setState(() => _docs!.remove(doc));
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gần đây'),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Đổi thư mục lưu',
            onPressed: _pickFolder,
          ),
        ],
      ),
      body: _needsFolder
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Chọn thư mục để lưu tài liệu, ví dụ Documents/SoanThao.\n'
                      'Trong app Drive hãy chọn đúng thư mục này.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _pickFolder,
                      child: const Text('Chọn thư mục'),
                    ),
                  ],
                ),
              ),
            )
          : docs == null
          ? const Center(child: CircularProgressIndicator())
          : docs.isEmpty
              ? const Center(child: Text('Bấm + để tạo. File cũ hơn mở từ app Drive.'))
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
      floatingActionButton: docs == null || _needsFolder
          ? null
          : FloatingActionButton(
              onPressed: _create,
              child: const Icon(Icons.add),
            ),
    );
  }
}

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.doc,
    required this.onChanged,
    required this.onPause,
  });

  final Doc doc;
  final VoidCallback onChanged;
  final VoidCallback onPause;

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
    _lifecycle = AppLifecycleListener(onPause: () => widget.onPause());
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

  Future<void> _insertNote() async {
    // Chèn sau vùng đang chọn để không mất chữ.
    final index = _controller.selection.end;
    final text = await showNoteDialog(context);
    if (!mounted || text.trim().isEmpty) return;
    _controller.replaceText(index, 0, BlockEmbed('note', text.trim()),
        TextSelection.collapsed(offset: index + 1));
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
                    embedBuilders: const [
                      DividerBuilder(),
                      LatexBuilder(),
                      NoteBuilder(),
                    ],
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
                  QuillToolbarCustomButtonOptions(
                    icon: const Icon(Icons.note_add_outlined),
                    tooltip: 'Ghi chú',
                    onPressed: _insertNote,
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

/// Hộp ghi chú. Nhấn ra ngoài là giữ lại nội dung; để trống nghĩa là bỏ.
Future<String> showNoteDialog(BuildContext context,
    [String initial = '']) async {
  var text = initial;
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: const Color(0xFFFFF4A3),
      title: const Text('Ghi chú', style: TextStyle(color: Colors.black87)),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        minLines: 4,
        maxLines: 8,
        style: const TextStyle(color: Colors.black87),
        decoration: const InputDecoration(
          hintText: 'Nhập thông tin...',
          hintStyle: TextStyle(color: Colors.black45),
          border: InputBorder.none,
        ),
        onChanged: (v) => text = v,
      ),
      actions: [
        if (initial.isNotEmpty)
          TextButton(
            onPressed: () {
              text = '';
              Navigator.pop(dialog);
            },
            child: const Text('Xóa ghi chú'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Xong'),
        ),
      ],
    ),
  );
  return text;
}

/// Ghi chú hiện thành tờ giấy nhỏ trong dòng chữ, chạm để mở.
class NoteBuilder extends EmbedBuilder {
  const NoteBuilder();

  @override
  String get key => 'note';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final note = embedContext.node.value.data as String;
    return GestureDetector(
      onTap: () async {
        final offset = embedContext.node.documentOffset;
        final text = (await showNoteDialog(context, note)).trim();
        if (!context.mounted || text == note) return;
        embedContext.controller.replaceText(
            offset,
            1,
            text.isEmpty ? '' : BlockEmbed('note', text),
            TextSelection.collapsed(offset: text.isEmpty ? offset : offset + 1));
      },
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 2),
        child: Icon(Icons.sticky_note_2, size: 22, color: Color(0xFFE6B800)),
      ),
    );
  }
}
