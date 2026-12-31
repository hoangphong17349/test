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
    await tester.enterText(find.widgetWithText(TextFormField, 'Bắt đầu nhập...'), 'Xin chào');
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Ghi chú'), findsOneWidget);
    final docs = await DocStore().load();
    expect(docs.single.body, 'Xin chào');
  });

  test('dữ liệu hỏng không làm app lỗi', () async {
    SharedPreferences.setMockInitialValues({'docs': 'abc'});
    expect(await DocStore().load(), isEmpty);
  });
}
