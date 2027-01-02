import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';

/// Đánh dấu trên dòng: nhóm số này đếm tiếp nhóm phía trên.
const continueKey = 'listcont';

/// Một nhóm là các dòng danh sách số nằm liền nhau.
class NumberGroup {
  NumberGroup(this.lines, this.after);

  final List<Line> lines;

  /// Số cuối của nhóm gần nhất phía trên, 0 nếu không có.
  final int after;

  bool get continued =>
      lines.any((l) => l.style.attributes[continueKey]?.value == true);

  int get start => continued ? after + 1 : 1;
}

Iterable<Line> _lines(Document document) sync* {
  for (final node in document.root.children) {
    if (node is Line) yield node;
    if (node is Block) yield* node.children.cast<Line>();
  }
}

bool _ordered(Line line) =>
    line.style.attributes[Attribute.list.key] == Attribute.ol;

bool _indented(Line line) =>
    line.style.attributes.containsKey(Attribute.indent.key);

List<NumberGroup> numberGroups(Document document) {
  final groups = <NumberGroup>[];
  var lines = <Line>[];
  var last = 0;
  void close() {
    if (lines.isEmpty) return;
    final group = NumberGroup(lines, last);
    groups.add(group);
    last = group.start + lines.length - 1;
    lines = [];
  }

  for (final line in _lines(document)) {
    if (!_ordered(line)) {
      close();
    } else if (!_indented(line)) {
      lines.add(line); // dòng thụt vào có cách đánh số riêng
    }
  }
  close();
  return groups;
}

void _mark(QuillController controller, Iterable<Line> lines, bool? value) {
  final delta = Delta();
  var done = 0;
  for (final line in lines) {
    final newline = line.documentOffset + line.length - 1;
    delta
      ..retain(newline - done)
      ..retain(1, {continueKey: value});
    done = newline + 1;
  }
  if (done > 0) {
    controller.compose(delta, controller.selection, ChangeSource.local);
  }
}

/// Bỏ đánh dấu còn sót trên dòng thường (do xuống dòng mang theo),
/// để danh sách tạo sau đó không tự đếm tiếp.
void clearStrayMarks(QuillController controller) => _mark(
    controller,
    _lines(controller.document)
        .where((l) =>
            !_ordered(l) && l.style.attributes.containsKey(continueKey))
        .toList(),
    null);

/// Vẽ số đầu dòng. Chạm vào số đầu nhóm để chọn đếm tiếp hay đếm từ 1.
class ListNumbers {
  ListNumbers(this.context, this.controller);

  final BuildContext context;
  final QuillController controller;

  String? _text;
  final _numbers = <int, int>{};
  final _heads = <int, NumberGroup>{};

  void _refresh() {
    // Chữ thuần được tính lại sau mỗi thay đổi, dùng làm mốc để nhớ kết quả.
    final text = controller.document.toPlainText();
    if (identical(text, _text)) return;
    _text = text;
    _numbers.clear();
    _heads.clear();
    for (final group in numberGroups(controller.document)) {
      for (var i = 0; i < group.lines.length; i++) {
        _numbers[group.lines[i].documentOffset] = group.start + i;
      }
      // Nhóm đầu tiên không có gì phía trên để đếm tiếp.
      if (group.after > 0) {
        _heads[group.lines.first.documentOffset] = group;
      }
    }
  }

  Widget? build(Node node, LeadingConfig config) {
    if (node is! Line || !_ordered(node)) return null;
    // Vẫn gọi để Quill đếm đúng các dòng thụt vào.
    var label = config.getIndexNumberByIndent!;
    _refresh();
    if (!_indented(node)) label = '${_numbers[node.documentOffset] ?? label}';
    final number = Container(
      alignment: AlignmentDirectional.topEnd,
      width: config.width,
      padding: EdgeInsetsDirectional.only(end: config.padding ?? 0),
      child: Text('$label.', style: config.style, softWrap: false),
    );
    final head = _indented(node) ? null : _heads[node.documentOffset];
    if (head == null) return number;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _choose(head),
      child: number,
    );
  }

  Future<void> _choose(NumberGroup group) async {
    final continued = group.continued;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.format_list_numbered),
          title: Text(continued ? 'Bắt đầu từ 1' : 'Đánh số tiếp'),
          onTap: () => Navigator.pop(sheet, true),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    _mark(controller, group.lines, continued ? null : true);
  }
}

/// Xóa lùi ở đầu dòng danh sách: nấc 1 bỏ số (hoặc chấm, ô tick) nhưng dòng
/// vẫn thụt vào; nấc 2 bỏ thụt, thoát hẳn danh sách.
/// Trả về false khi đã tự xử lý, để trình soạn thảo không nối lên dòng trên.
bool handleListBackspace(
    QuillController controller, int index, int len, Object? data) {
  final selection = controller.selection;
  if (len != 1 ||
      data != '' ||
      !selection.isCollapsed ||
      selection.start != index + 1 ||
      controller.document.toPlainText()[index] != '\n') {
    return true;
  }
  final line = controller.document.queryChild(index + 1).node;
  if (line is! Line) return true;
  final newline = line.documentOffset + line.length - 1;
  final attributes = line.style.attributes;
  final indented = attributes.containsKey(Attribute.indent.key);
  // Độ dài 0: chỉ đổi dòng này. Độ dài 1 thì Quill đổi lan sang dòng dưới.
  void format(Attribute attribute) =>
      controller.formatText(newline, 0, attribute);
  if (attributes.containsKey(Attribute.list.key)) {
    format(Attribute.clone(Attribute.list, null));
    if (!indented) format(Attribute.indentL1);
  } else if (indented) {
    format(Attribute.clone(Attribute.indent, null));
  } else {
    return true;
  }
  return false;
}

/// Danh sách thụt sâu hơn mặc định một chút. Dòng đã bỏ số (nấc 1 của phím xóa)
/// thụt bằng chữ trong danh sách để không bị nhảy sang trái.
DefaultStyles listStyles(BuildContext context) {
  final base = DefaultStyles.getInstance(context).lists!;
  return DefaultStyles(
    lists: base.copyWith(
      indentWidthBuilder: (block, context, count, numberWidth) {
        final spacing =
            base.indentWidthBuilder(block, context, count, numberWidth);
        final attributes = block.style.attributes;
        if (attributes.containsKey(Attribute.list.key)) {
          return HorizontalSpacing(spacing.left + 64, spacing.right);
        }
        final indent = attributes[Attribute.indent.key]?.value;
        if (indent is int &&
            !attributes.containsKey(Attribute.blockQuote.key) &&
            !attributes.containsKey(Attribute.codeBlock.key)) {
          return HorizontalSpacing(indent * 96.0, spacing.right);
        }
        return spacing;
      },
    ),
  );
}
