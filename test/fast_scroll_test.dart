import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soan_thao/fast_scroll.dart';
import 'package:soan_thao/main.dart';

import 'fake_folder.dart';

List<Map<String, dynamic>> chapters({required bool headings}) => [
      for (var c = 1; c <= 3; c++) ...[
        {'insert': 'Chương $c'},
        {
          'insert': '\n',
          if (headings) 'attributes': {'header': 1}
        },
        {'insert': 'dòng chữ\n' * 60},
      ]
    ];

Future<ScrollPosition> openAndScroll(
    WidgetTester tester, List<Map<String, dynamic>> content) async {
  SharedPreferences.setMockInitialValues({});
  fakeFolder()['Dài.sdoc'] =
      jsonEncode({'title': 'Dài', 'body': '', 'content': content});
  await tester.pumpWidget(const EditorApp());
  await tester.pumpAndSettle();
  await tester.tap(find.text('Dài'));
  await tester.pumpAndSettle();
  await tester.drag(find.byType(QuillEditor), const Offset(0, -200));
  await tester.pump(const Duration(milliseconds: 500));
  return tester
      .state<ScrollableState>(find
          .descendant(
              of: find.byType(QuillEditor), matching: find.byType(Scrollable))
          .first)
      .position;
}

void main() {
  test('tìm đúng vị trí tiêu đề, kể cả sau công thức', () {
    final found = findHeadings([
      {
        'insert': {'latex': 'x'}
      },
      {'insert': '\nMột'},
      {
        'insert': '\n',
        'attributes': {'header': 2}
      },
    ]);
    expect(found.single.offset, 2);
    expect(found.single.level, 2);
    expect(found.single.text, 'Một');
  });

  testWidgets('có tiêu đề: kéo thanh thì nhảy tới tiêu đề', (tester) async {
    final position = await openAndScroll(tester, chapters(headings: true));
    final gesture = await tester
        .startGesture(tester.getCenter(find.byKey(const Key('fast-thumb'))));
    await gesture.moveBy(const Offset(0, 30));
    await gesture.moveBy(const Offset(0, 2000));
    await tester.pump();
    final third = position.pixels;
    expect(find.text('Chương 2'), findsWidgets);

    // Nhích nhẹ vẫn đứng ở tiêu đề đó.
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(position.pixels, third);

    // Tiêu đề thứ ba phải nằm sát mép trên.
    final editor =
        tester.state<EditorState>(find.byType(QuillRawEditor)).renderEditor;
    final offset = findHeadings(chapters(headings: true))[2].offset;
    final y = editor
        .localToGlobal(
            editor.getLocalRectForCaret(TextPosition(offset: offset)).topLeft)
        .dy;
    expect(y, closeTo(tester.getTopLeft(find.byType(QuillEditor)).dy, 24));

    await gesture.up();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('không có tiêu đề: cuộn nhanh bình thường', (tester) async {
    final position = await openAndScroll(tester, chapters(headings: false));
    final gesture = await tester
        .startGesture(tester.getCenter(find.byKey(const Key('fast-thumb'))));
    await gesture.moveBy(const Offset(0, 30));
    await gesture.moveBy(const Offset(0, 2000));
    await tester.pump();
    expect(position.pixels, position.maxScrollExtent);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(position.pixels, lessThan(position.maxScrollExtent));
    await gesture.up();
    await tester.pump(const Duration(seconds: 3));
  });
}
