import 'package:flutter/services.dart';

const driveChannel = MethodChannel('drive_sync');

/// Đổi Delta của Quill thành chữ thuần để lưu thành file .txt.
String exportText(List<dynamic> ops) {
  final out = StringBuffer();
  for (final op in ops) {
    final insert = op['insert'];
    if (insert is String) {
      out.write(insert);
    } else if (insert is Map && insert.containsKey('latex')) {
      out.write('\$${insert['latex']}\$');
    } else if (insert is Map && insert.containsKey('divider')) {
      out.write('----------');
    }
  }
  return out.toString();
}

/// Gửi một tài liệu sang app Drive. Bỏ qua tài liệu trống.
Future<void> sendToDrive(String id, String title, List<dynamic> ops) async {
  final text = exportText(ops);
  if (title.trim().isEmpty && text.trim().isEmpty) return;
  try {
    await driveChannel
        .invokeMethod('save', {'id': id, 'name': title.trim(), 'text': text});
  } on MissingPluginException {
    // Nền tảng không hỗ trợ (ví dụ khi chạy test).
  } on PlatformException {
    // Không gửi được: tài liệu vẫn còn trong app, lần sau gửi lại.
  }
}
