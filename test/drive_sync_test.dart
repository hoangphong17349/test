import 'package:flutter_test/flutter_test.dart';
import 'package:soan_thao/drive_sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('gửi đúng nội dung, bỏ qua tài liệu trống', () async {
    final calls = <Map<dynamic, dynamic>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(driveChannel, (call) async {
      calls.add(call.arguments as Map);
      return true;
    });

    await sendToDrive('1', '  ', [
      {'insert': '\n'}
    ]);
    await sendToDrive('2', 'Toán', [
      {'insert': 'Cho '},
      {
        'insert': {'latex': 'x^2'}
      },
      {'insert': '\n'},
      {
        'insert': {'divider': 'hr'}
      },
      {'insert': '\n'},
    ]);

    expect(calls.single['name'], 'Toán');
    expect(calls.single['text'], 'Cho \$x^2\$\n----------\n');
  });
}
