import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_quill/flutter_quill.dart';

import 'doc_store.dart';
import 'fast_scroll.dart';
import 'list_number.dart';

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
  int _session = 0;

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
        _session++; // bỏ lịch sử liên kết đang mở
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
        await _open(found, fromDrive: true);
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

  /// Mở trình soạn thảo. Đi theo liên kết thì nút quay lại về tài liệu trước.
  /// Tài liệu do Drive mở ([fromDrive]) thì quay lại hết là về app Drive.
  Future<void> _open(Doc doc, {bool fromDrive = false}) async {
    _editing = true;
    final session = ++_session;
    final history = <(String, int)>[];
    Doc? current = doc;
    while (current != null) {
      final shown = current;
      final linked = await Navigator.push<Doc>(
        context,
        MaterialPageRoute(
          builder: (_) => EditorPage(
            doc: shown,
            onChanged: () => _store.schedule(shown),
            onPause: _store.flush,
            findLink: (link) => _store.findLink(link, shown.file),
          ),
        ),
      );
      await _store.flush();
      if (shown.file != null) await _store.remember(shown.file!);
      if (!mounted || session != _session) break;
      current = linked;
      if (linked != null) {
        if (shown.file != null) history.add((shown.file!, shown.tab));
      } else if (history.isNotEmpty) {
        final (file, tab) = history.removeLast();
        current = await _store.open(file);
        current?.tab = tab;
        if (!mounted) return;
      }
    }
    if (session == _session) {
      _editing = false;
      if (fromDrive) await _store.backToDrive();
    }
    final docs = await _store.load();
    if (mounted) setState(() => _docs = docs);
  }

  Future<void> _copyId(Doc doc) async {
    final id = await _store.ensureId(doc);
    await Clipboard.setData(ClipboardData(text: id));
    _messenger.currentState
        ?.showSnackBar(SnackBar(content: Text('Đã sao chép ID: $id')));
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
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) =>
                            v == 'id' ? _copyId(doc) : _delete(doc),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'id', child: Text('Sao chép ID')),
                          PopupMenuItem(value: 'delete', child: Text('Xóa')),
                        ],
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
    required this.findLink,
  });

  final Doc doc;
  final VoidCallback onChanged;
  final VoidCallback onPause;
  final Future<(String, Doc)?> Function(String link) findLink;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  // Mỗi tab có bộ điều khiển riêng, đổi tab thì tạo lại.
  late DocTab _tab;
  late QuillController _controller;
  late ListNumbers _listNumbers;
  late ScrollController _scroll;
  late FocusNode _focus;
  late GlobalKey<EditorState> _editorKey;
  late StreamSubscription<DocChange> _changes;
  late final AppLifecycleListener _lifecycle;

  List<DocTab> get _tabs => widget.doc.tabs;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onPause: () => widget.onPause());
    _load(widget.doc.tab.clamp(0, _tabs.length - 1));
  }

  void _load(int index) {
    widget.doc.tab = index;
    final tab = _tab = _tabs[index];
    final controller = _controller = QuillController(
      document: widget.doc.toDocument(index),
      selection: const TextSelection.collapsed(offset: 0),
    );
    // Giữ nội dung đọc được, để phần xem trước tính đủ mọi tab.
    tab.content ??= controller.document.toDelta().toJson();
    _scroll = ScrollController();
    _focus = FocusNode();
    _editorKey = GlobalKey<EditorState>();
    _listNumbers = ListNumbers(context, controller);
    controller.onReplaceText = (index, len, data) =>
        handleListBackspace(controller, index, len, data);
    _changes = controller.document.changes.listen((_) {
      tab.content = controller.document.toDelta().toJson();
      _changed();
      clearStrayMarks(controller);
    });
  }

  void _changed() {
    widget.doc.body = [for (final t in _tabs) t.text]
        .where((t) => t.isNotEmpty)
        .join('\n');
    widget.onChanged();
  }

  /// Bỏ bộ điều khiển của tab cũ sau khi màn hình đã vẽ xong tab mới.
  void _release() {
    final controller = _controller;
    final scroll = _scroll;
    final focus = _focus;
    _changes.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.dispose();
      scroll.dispose();
      focus.dispose();
    });
  }

  void _show(int index) {
    if (_tabs[index] == _tab) {
      setState(() => widget.doc.tab = index);
      return;
    }
    setState(() {
      _release();
      _load(index);
    });
  }

  void _addTab() {
    var number = 1;
    while (_tabs.any((t) => t.name == 'Tab $number')) {
      number++;
    }
    _tabs.add(DocTab('Tab $number', [
      {'insert': '\n'}
    ]));
    _show(_tabs.length - 1);
    _changed();
  }

  void _moveTab(DocTab tab, int step) {
    final from = _tabs.indexOf(tab);
    _tabs
      ..removeAt(from)
      ..insert(from + step, tab);
    _show(_tabs.indexOf(_tab));
    _changed();
  }

  Future<void> _deleteTab(DocTab tab) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xoá ${tab.name}?'),
        content: const Text('Nội dung trong tab này sẽ mất.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final index = _tabs.indexOf(tab);
    _tabs.removeAt(index);
    _show(tab == _tab
        ? index.clamp(0, _tabs.length - 1)
        : _tabs.indexOf(_tab));
    _changed();
  }

  void _tabList() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, refresh) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Các tab'),
                trailing: IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'Tab mới',
                  onPressed: () {
                    Navigator.pop(sheet);
                    _addTab();
                  },
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (i, tab) in _tabs.indexed)
                      ListTile(
                        selected: tab == _tab,
                        title: Text(tab.name),
                        onTap: () {
                          Navigator.pop(sheet);
                          _show(i);
                        },
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'delete') {
                              await _deleteTab(tab);
                            } else {
                              _moveTab(tab, v == 'up' ? -1 : 1);
                            }
                            if (sheet.mounted) refresh(() {});
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                                value: 'up',
                                enabled: i > 0,
                                child: const Text('Di chuyển lên')),
                            PopupMenuItem(
                                value: 'down',
                                enabled: i < _tabs.length - 1,
                                child: const Text('Di chuyển xuống')),
                            PopupMenuItem(
                                value: 'delete',
                                enabled: _tabs.length > 1,
                                child: const Text('Xoá')),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabBar() {
    final index = _tabs.indexOf(_tab);
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Tab trước',
          onPressed: index > 0 ? () => _show(index - 1) : null,
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: _tabList,
            icon: const Icon(Icons.expand_less),
            label: Text(_tab.name),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Tab sau',
          onPressed: index < _tabs.length - 1 ? () => _show(index + 1) : null,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _changes.cancel();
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

  void _message(String text) => _messenger.currentState
      ?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _insertLink() async {
    final selection = _controller.selection;
    final input = await showLinkDialog(context);
    if (input == null || !mounted) return;
    final found = await widget.findLink(input);
    if (!mounted) return;
    if (found == null) return _message('Không tìm thấy tài liệu này');
    final (link, target) = found;
    // Có bôi đen chữ thì dùng chữ đó làm tên liên kết.
    final selected = _controller.document
        .toPlainText()
        .substring(selection.start, selection.end)
        .replaceAll(RegExp(r'[\n\uFFFC]'), ' ')
        .trim();
    // Không bôi đen: liên kết ID hiện ID, liên kết đường dẫn hiện tên file.
    final file = target.file!.split('/').last;
    final name = link.toLowerCase().endsWith(extension)
        ? file.substring(0, file.length - extension.length)
        : link;
    final label = selected.isEmpty ? name : selected;
    _controller.replaceText(
        selection.start,
        selection.end - selection.start,
        BlockEmbed('doclink', '$link|$label'),
        TextSelection.collapsed(offset: selection.start + 1));
  }

  Future<void> _follow(String link) async {
    final target = (await widget.findLink(link))?.$2;
    if (!mounted) return;
    if (target == null) return _message('Tài liệu được liên kết không còn');
    if (target.file == widget.doc.file) return _message('Đang mở tài liệu này');
    Navigator.pop(context, target);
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
                key: ObjectKey(_controller),
                controller: _scroll,
                stops: _headingStops,
                // Builder: lấy kiểu chữ bên trong Scaffold. Context bên ngoài
                // cho chữ đỏ báo lỗi mặc định của Flutter.
                child: Builder(
                  builder: (context) => QuillEditor.basic(
                    controller: _controller,
                    scrollController: _scroll,
                    focusNode: _focus,
                    config: QuillEditorConfig(
                      editorKey: _editorKey,
                      customStyles: listStyles(context),
                      // ignore: experimental_member_use
                      customLeadingBlockBuilder: _listNumbers.build,
                      autoFocus: true,
                      expands: true,
                      padding: const EdgeInsets.all(16),
                      placeholder: 'Bắt đầu nhập...',
                      embedBuilders: [
                        const DividerBuilder(),
                        const LatexBuilder(),
                        const NoteBuilder(),
                        DocLinkBuilder(_follow),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            QuillSimpleToolbar(
              key: ObjectKey(_controller),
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
                    icon: const Icon(Icons.link),
                    tooltip: 'Liên kết tài liệu',
                    onPressed: _insertLink,
                  ),
                  QuillToolbarCustomButtonOptions(
                    icon: const Icon(Icons.note_add_outlined),
                    tooltip: 'Ghi chú',
                    onPressed: _insertNote,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _tabBar(),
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
      Divider(thickness: 2.5, color: Theme.of(context).colorScheme.outline);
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

/// Trả về ID hoặc tên file người dùng nhập, hoặc null nếu hủy hay để trống.
Future<String?> showLinkDialog(BuildContext context) async {
  var text = '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Liên kết tài liệu'),
      content: TextField(
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(
          hintText: 'Tên file hoặc ID',
          helperText: 'Gõ tên file hoặc dán ID',
        ),
        onChanged: (v) => text = v,
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialog), child: const Text('Hủy')),
        TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Chèn')),
      ],
    ),
  );
  final input = text.trim();
  return ok == true && input.isNotEmpty ? input : null;
}

/// Liên kết tới tài liệu khác, chạm để mở. Dữ liệu dạng "đích|tên", đích là ID
/// hoặc đường dẫn tương đối đuôi .sdoc.
class DocLinkBuilder extends EmbedBuilder {
  const DocLinkBuilder(this.onTap);

  final void Function(String link) onTap;

  @override
  String get key => 'doclink';

  @override
  bool get expanded => false;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final data = embedContext.node.value.data as String;
    final split = data.indexOf('|');
    final color = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: () => onTap(data.substring(0, split)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.link, size: 18, color: color),
        Flexible(
          child: Text(
            data.substring(split + 1),
            overflow: TextOverflow.ellipsis,
            style: embedContext.textStyle.copyWith(
                color: color, decoration: TextDecoration.underline),
          ),
        ),
      ]),
    );
  }
}
