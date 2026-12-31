import 'dart:convert';

import 'package:flutter/material.dart';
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

  testWidgets('Drive yêu cầu mở file thì mở đúng tài liệu', (tester) async {
    files['Toán.sdoc'] =
        jsonEncode({'title': 'Tên cũ', 'body': 'abc', 'content': null});
    launchFile = 'Toán.sdoc';
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();

    // Mở trình soạn thảo, tiêu đề theo tên file đã đổi ở Drive.
    expect(find.byType(EditorPage), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Toán'), findsOneWidget);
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
