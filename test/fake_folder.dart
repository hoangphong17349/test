import 'package:flutter_test/flutter_test.dart';
import 'package:soan_thao/doc_store.dart';

String? launchFile;
int backToDriveCount = 0;

/// Giả lập thư mục chung bằng một Map tên file -> nội dung.
Map<String, String> fakeFolder() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final files = <String, String>{};
  launchFile = null;
  backToDriveCount = 0;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(folderChannel, (call) async {
    final args = (call.arguments ?? {}) as Map;
    final name = args['name'] as String?;
    switch (call.method) {
      case 'hasFolder':
        return true;
      case 'takeLaunchFile':
        final file = launchFile;
        launchFile = null;
        return file;
      case 'backToDrive':
        backToDriveCount++;
      case 'list':
        return [
          for (final n in files.keys) {'name': n, 'size': 1, 'modified': 0}
        ];
      case 'read':
        return files[name];
      case 'write':
        files[name!] = args['text'] as String;
      case 'rename':
        final dir = name!.substring(0, name.lastIndexOf('/') + 1);
        files['$dir${args['to']}'] = files.remove(name)!;
      case 'delete':
        files.remove(name);
    }
    return null;
  });
  return files;
}
