import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soan_thao/main.dart';

void main() {
  testWidgets('tạo, nhập và lưu tài liệu', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Chưa đặt tên'), 'Ghi chú');
    await tester.tap(find.byIcon(Icons.horizontal_rule));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('Ghi chú'), findsOneWidget);
    final docs = await DocStore().load();
    expect(docs.single.content.toString(), contains('divider'));
  });

  testWidgets('chèn công thức LaTeX', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const EditorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.functions));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        r'$x^2$');
    await tester.tap(find.text('Chèn'));
    await tester.pumpAndSettle();

    final docs = await DocStore().load();
    expect(docs.single.content!.first['insert'], {'latex': 'x^2'});
  });

  test('dữ liệu hỏng không làm app lỗi', () async {
    SharedPreferences.setMockInitialValues({'docs': 'abc'});
    expect(await DocStore().load(), isEmpty);
  });

  test('giữ định dạng và đọc được tài liệu bản cũ', () {
    final old = Doc(id: '1', body: 'Xin chào');
    expect(old.toDocument().toPlainText(), 'Xin chào\n');

    final rich = Doc.fromJson({
      'id': '2',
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
