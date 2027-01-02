import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show
        ChangeSource,
        EditorState,
        Line,
        QuillController,
        QuillEditor,
        QuillRawEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soan_thao/main.dart';

import 'fake_folder.dart';

void main() {
  late Map<String, String> files;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    files = fakeFolder();
  });

  Future<void> newDoc(WidgetTester tester) async {
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> read(String name) =>
      jsonDecode(files[name]!) as Map<String, dynamic>;

  testWidgets('tạo, đặt tên thì file đổi tên theo', (tester) async {
    await newDoc(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(files.keys, ['Chưa đặt tên.sdoc']);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Chưa đặt tên'), 'Ghi chú');
    await tester.tap(find.byIcon(Icons.horizontal_rule));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(files.keys, ['Ghi chú.sdoc']);
    expect(read('Ghi chú.sdoc')['content'].toString(), contains('divider'));
    expect(find.text('Ghi chú'), findsOneWidget);
  });

  testWidgets('chèn công thức LaTeX', (tester) async {
    await newDoc(tester);
    await tester.tap(find.byIcon(Icons.functions));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        r'$x^2$');
    await tester.tap(find.text('Chèn'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));

    expect(read('Chưa đặt tên.sdoc')['content'].first['insert'],
        {'latex': 'x^2'});
  });

  testWidgets('ghi chú: nhấn ra ngoài vẫn giữ, mở lại được và xóa được',
      (tester) async {
    await newDoc(tester);
    await tester.tap(find.byIcon(Icons.note_add_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField)),
        'nhớ nộp bài');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(read('Chưa đặt tên.sdoc')['content'].first['insert'],
        {'note': 'nhớ nộp bài'});

    await tester.tap(find.byIcon(Icons.sticky_note_2));
    await tester.pumpAndSettle();
    expect(find.text('nhớ nộp bài'), findsOneWidget);
    await tester.tap(find.text('Xóa ghi chú'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byIcon(Icons.sticky_note_2), findsNothing);
    expect(read('Chưa đặt tên.sdoc')['content'].toString(),
        isNot(contains('note')));
  });

  testWidgets('danh sách chấm, số và checkbox', (tester) async {
    await newDoc(tester);
    for (final (icon, value) in [
      (Icons.format_list_bulleted, 'bullet'),
      (Icons.format_list_numbered, 'ordered'),
      (Icons.check_box, 'unchecked'),
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(read('Chưa đặt tên.sdoc')['content'].last['attributes']['list'],
          value);
    }
  });

  testWidgets('Drive yêu cầu mở file thì mở đúng tài liệu', (tester) async {
    files['Toán.sdoc'] =
        jsonEncode({'title': 'Tên cũ', 'body': 'abc', 'content': null});
    launchFile = 'Toán.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();

    // Mở trình soạn thảo, tiêu đề theo tên file đã đổi ở Drive.
    expect(find.byType(EditorPage), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Toán'), findsOneWidget);

    // Quay lại thì về app Drive.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(backToDriveCount, 1);

    // Mở ngay trong Soạn thảo thì quay lại chỉ về danh sách.
    await tester.tap(find.text('Toán'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(backToDriveCount, 1);
  });

  testWidgets('chỉ hiện file gần đây, vẫn mở được file cũ từ Drive',
      (tester) async {
    for (final n in ['A', 'B']) {
      files['$n.sdoc'] =
          jsonEncode({'title': n, 'body': '', 'content': null});
    }
    SharedPreferences.setMockInitialValues({
      'recent': ['A.sdoc']
    });
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsNothing);

    launchFile = 'B.sdoc';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(EditorPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // File vừa mở lên đầu danh sách.
    expect(tester.getTopLeft(find.text('B')).dy,
        lessThan(tester.getTopLeft(find.text('A')).dy));
  });

  test('tài liệu trong thư mục con lưu và đổi tên tại chỗ', () async {
    files['Lớp 12/Toán.sdoc'] =
        jsonEncode({'title': 'Toán', 'body': '', 'content': null});
    final store = DocStore();
    final doc = (await store.load()).single;
    doc.title = 'Lý';
    store.schedule(doc);
    await store.flush();

    expect(files.keys, ['Lớp 12/Lý.sdoc']);
    expect(doc.file, 'Lớp 12/Lý.sdoc');
  });

  testWidgets('chèn liên kết từ gợi ý, hỏi rồi mới mở', (tester) async {
    files['Đích.sdoc'] =
        jsonEncode({'title': 'Đích', 'body': '', 'content': null});
    files['Khác.sdoc'] =
        jsonEncode({'title': 'Khác', 'body': '', 'content': null});
    await newDoc(tester);
    await tester.tap(find.byIcon(Icons.link));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)), 'dich');
    await tester.pumpAndSettle();
    expect(find.descendant(of: dialog, matching: find.text('Khác')),
        findsNothing);
    await tester.tap(find.descendant(of: dialog, matching: find.text('Đích')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(read('Chưa đặt tên.sdoc')['content'].first['insert'],
        {'doclink': 'Đích.sdoc|Đích'});

    await tester.tap(find.text('Đích'));
    await tester.pumpAndSettle();
    // Mới hỏi, chưa sang.
    expect(find.widgetWithText(TextFormField, 'Chưa đặt tên'), findsOneWidget);
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Đích'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
        find.widgetWithText(TextFormField, 'Chưa đặt tên'), findsOneWidget);

    // Mất file đích thì cho chọn lại.
    files.remove('Đích.sdoc');
    await tester.tap(find.text('Đích'));
    await tester.pumpAndSettle();
    expect(find.text('Mở'), findsNothing);
    await tester.tap(find.text('Chọn lại file'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Khác')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(read('Chưa đặt tên.sdoc')['content'].first['insert'],
        {'doclink': 'Khác.sdoc|Khác'});
  });

  test('liên kết tương đối: thư mục, dấu tiếng Việt, nhập lại', () async {
    String file(String title) =>
        jsonEncode({'title': title, 'body': '', 'content': null});
    files['A/Một.sdoc'] = file('Một');
    files['A/B/Hai ba.sdoc'] = file('Hai ba');
    files['Bốn.sdoc'] = file('Bốn');
    final store = DocStore();
    const from = 'A/Một.sdoc';

    expect(relativeLink('A/B/Hai ba.sdoc', from), 'B/Hai ba.sdoc');
    expect(relativeLink('Bốn.sdoc', from), '../Bốn.sdoc');
    expect((await store.findLink('B/Hai ba.sdoc', from))!.file,
        'A/B/Hai ba.sdoc');
    expect(await store.findLink('../../Bốn.sdoc', from), isNull);
    // "ố" gõ dạng tổ hợp (ô + dấu sắc) vẫn ra đúng file.
    expect(
        (await store.findLink('../B\u00f4\u0301n.sdoc', from))!.file,
        'Bốn.sdoc');

    files.remove('Bốn.sdoc');
    expect(await store.findLink('../Bốn.sdoc', from), isNull);
    files['Bốn.sdoc'] = file('Bốn');
    expect(await store.findLink('../Bốn.sdoc', from), isNotNull);
  });

  testWidgets('danh sách số: đánh số tiếp và bắt đầu từ 1', (tester) async {
    const ol = {
      'insert': '\n',
      'attributes': {'list': 'ordered'}
    };
    files['A.sdoc'] = jsonEncode({
      'title': 'A',
      'body': '',
      'content': [
        {'insert': 'a'},
        ol,
        {'insert': 'b'},
        ol,
        {'insert': 'ghi chú\nc'},
        ol,
        {'insert': 'd'},
        ol,
      ]
    });
    launchFile = 'A.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    expect(find.text('1.'), findsNWidgets(2));

    Future<void> choose(String number, String option) async {
      await tester.tap(find.text(number).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
    }

    await choose('1.', 'Đánh số tiếp');
    expect(find.text('3.'), findsOneWidget);
    expect(find.text('4.'), findsOneWidget);
    expect(read('A.sdoc')['content'].toString(), contains('listcont'));

    // Thêm dòng ở nhóm trên thì nhóm dưới tự cập nhật.
    final controller =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    controller.replaceText(1, 0, '\n', null);
    await tester.pumpAndSettle();
    expect(find.text('5.'), findsOneWidget);

    await choose('4.', 'Bắt đầu từ 1');
    expect(find.text('5.'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(read('A.sdoc')['content'].toString(), isNot(contains('listcont')));
  });

  testWidgets('phím xóa: bỏ số, rồi thoát danh sách, rồi mới lên dòng trên',
      (tester) async {
    const ol = {
      'insert': '\n',
      'attributes': {'list': 'ordered'}
    };
    files['A.sdoc'] = jsonEncode({
      'title': 'A',
      'body': '',
      'content': [
        {'insert': 'a'},
        ol,
        ol,
      ]
    });
    launchFile = 'A.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    final controller =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    controller.updateSelection(
        const TextSelection.collapsed(offset: 2), ChangeSource.local);
    await tester.pumpAndSettle();

    // Bàn phím điện thoại xóa ký tự xuống dòng trước con trỏ.
    Future<void> backspace() async {
      final text = controller.document.toPlainText();
      final at = controller.selection.start;
      tester.testTextInput.updateEditingValue(TextEditingValue(
          text: text.substring(0, at - 1) + text.substring(at),
          selection: TextSelection.collapsed(offset: at - 1)));
      await tester.pumpAndSettle();
    }

    Map<String, dynamic>? attributes() =>
        (controller.document.queryChild(2).node! as Line).style.toJson();

    double caretLeft() => tester
        .state<EditorState>(find.byType(QuillRawEditor))
        .renderEditor
        .getLocalRectForCaret(const TextPosition(offset: 2))
        .left;
    // Chữ trong danh sách thụt 96; bỏ số xong vẫn đứng nguyên chỗ đó.
    final before = caretLeft();

    await backspace();
    expect(caretLeft(), before);
    expect(attributes(), {'indent': 1});
    expect(controller.selection.start, 2);
    expect(find.text('2.'), findsNothing);
    expect(tester.testTextInput.editingState!['text'], 'a\n\n');

    await backspace();
    expect(attributes(), isNull);
    expect(controller.selection.start, 2);

    await backspace();
    expect(controller.document.toPlainText(), 'a\n');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('chữ trong danh sách cùng kiểu với chữ thường', (tester) async {
    files['A.sdoc'] = jsonEncode({
      'title': 'A',
      'body': '',
      'content': [
        {'insert': 'thường\ntrong list'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered'}
        },
      ]
    });
    launchFile = 'A.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();

    TextStyle styleOf(String text) {
      final rich = tester.widget<RichText>(find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText() == text));
      TextStyle? result;
      void walk(InlineSpan span, TextStyle inherited) {
        final style = inherited.merge(span.style);
        if (span is TextSpan) {
          if (span.text == text) result = style;
          span.children?.forEach((c) => walk(c, style));
        }
      }

      walk(rich.text, const TextStyle());
      return result!;
    }

    final normal = styleOf('thường');
    final listed = styleOf('trong list');
    expect(listed.color, normal.color);
    expect(listed.fontFamily, normal.fontFamily);
  });

  testWidgets('phím xóa ở giữa danh sách không đụng dòng dưới', (tester) async {
    const ol = {
      'insert': '\n',
      'attributes': {'list': 'ordered'}
    };
    files['A.sdoc'] = jsonEncode({
      'title': 'A',
      'body': '',
      'content': [
        {'insert': 'a'},
        ol,
        {'insert': 'b'},
        ol,
        {'insert': 'c'},
        ol,
      ]
    });
    launchFile = 'A.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    final controller =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    controller.updateSelection(
        const TextSelection.collapsed(offset: 2), ChangeSource.local);

    List<Map<String, dynamic>?> styles() => [
          for (final offset in [0, 2, 4])
            (controller.document.queryChild(offset).node! as Line)
                .style
                .toJson()
        ];

    for (final middle in [
      {'indent': 1},
      null
    ]) {
      controller.replaceText(
          1, 1, '', const TextSelection.collapsed(offset: 1));
      // Bị chặn nên chữ và con trỏ giữ nguyên.
      await tester.pumpAndSettle();
      expect(controller.document.toPlainText(), 'a\nb\nc\n');
      expect(styles(), [
        {'list': 'ordered'},
        middle,
        {'list': 'ordered'}
      ]);
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('tab: tạo, chuyển, di chuyển và xoá', (tester) async {
    files['A.sdoc'] = jsonEncode({
      'title': 'A',
      'body': 'một',
      'content': [
        {'insert': 'một\n'}
      ]
    });
    launchFile = 'A.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();

    QuillController controller() =>
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    String shown() => controller().document.toPlainText();
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
    }

    List<String> saved() => [
          for (final t in read('A.sdoc')['tabs'] as List)
            '${t['name']}:${(t['content'] as List).first['insert']}'
        ];

    await tap(find.text('Tab 1'));
    await tap(find.byTooltip('Tab mới'));
    expect(shown(), '\n');
    controller().replaceText(
        0, 0, 'hai', const TextSelection.collapsed(offset: 3));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(saved(), ['Tab 1:một\n', 'Tab 2:hai\n']);
    expect(read('A.sdoc')['body'], 'một\nhai');

    await tap(find.byTooltip('Tab trước'));
    expect(shown(), 'một\n');
    await tap(find.byTooltip('Tab sau'));
    expect(shown(), 'hai\n');

    await tap(find.text('Tab 2'));
    await tap(find.byType(PopupMenuButton<String>).last);
    await tap(find.text('Di chuyển lên'));
    expect(saved(), ['Tab 2:hai\n', 'Tab 1:một\n']);

    await tap(find.byType(PopupMenuButton<String>).first);
    await tap(find.text('Xoá'));
    await tap(find.widgetWithText(TextButton, 'Xoá'));
    expect(read('A.sdoc')['content'].first['insert'], 'một\n');
    expect(read('A.sdoc')['tabs'], isNull);
    expect(shown(), 'một\n');
  });

  test('chuyển tài liệu cũ, không ghi đè file trùng tên', () async {
    SharedPreferences.setMockInitialValues({
      'docs': jsonEncode([
        {'id': '1', 'title': 'A', 'body': 'cũ'}
      ])
    });
    files['A.sdoc'] = 'hỏng';
    final store = DocStore();
    await store.migrate();

    expect(files['A.sdoc'], 'hỏng');
    expect(read('A (1).sdoc')['body'], 'cũ');
    expect((await SharedPreferences.getInstance()).getString('docs'), isNull);
    expect((await store.load()).single.file, 'A (1).sdoc');
  });

  test('giữ định dạng và đọc được tài liệu bản cũ', () {
    final old = Doc(body: 'Xin chào');
    expect(old.toDocument().toPlainText(), 'Xin chào\n');

    final rich = Doc.fromJson({
      'title': '',
      'body': 'Đậm',
      'content': [
        {
          'insert': 'Đậm',
          'attributes': {'bold': true}
        },
        {'insert': '\n'}
      ],
    });
    expect(rich.toDocument().toDelta().toJson(), rich.content);
  });
}
