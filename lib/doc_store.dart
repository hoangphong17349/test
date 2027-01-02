import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

const folderChannel = MethodChannel('folder');
const extension = '.sdoc';
const maxRecent = 10;

/// Một tab (thẻ trang) trong tài liệu.
class DocTab {
  DocTab(this.name, this.content);

  String name;
  List<dynamic>? content;

  String get text => [
        for (final op in content ?? const [])
          if (op['insert'] is String) op['insert'] as String
      ].join().trim();

  Map<String, dynamic> toJson() => {'name': name, 'content': content};
}

class Doc {
  Doc(
      {this.file,
      this.title = '',
      this.body = '',
      List<dynamic>? content,
      List<DocTab>? tabs})
      : tabs = tabs ?? [DocTab('Tab 1', content)];

  factory Doc.fromJson(Map<String, dynamic> json, {String? file}) => Doc(
        file: file,
        title: json['title'] as String,
        body: json['body'] as String,
        content: json['content'] as List<dynamic>?,
        tabs: (json['tabs'] as List<dynamic>?)
            ?.map((t) => DocTab(
                t['name'] as String, t['content'] as List<dynamic>?))
            .toList(),
      );

  /// Tên file trong thư mục chung, null nếu chưa ghi lần nào.
  String? file;
  String title;

  /// Chữ thuần, dùng để xem trước ở danh sách.
  String body;

  /// Luôn có ít nhất một tab.
  final List<DocTab> tabs;

  /// Tab đang mở, không lưu vào file.
  int tab = 0;

  /// Nội dung tab đầu, kèm định dạng (Delta của Quill). Bản cũ chưa có trường này.
  List<dynamic>? get content => tabs.first.content;

  String get displayTitle => title.trim().isEmpty ? 'Chưa đặt tên' : title;

  Document toDocument([int index = 0]) {
    final ops = tabs[index].content ??
        [
          {'insert': index == 0 ? '$body\n' : '\n'}
        ];
    try {
      return Document.fromJson(ops);
    } catch (_) {
      return Document()..insert(0, index == 0 ? body : tabs[index].text);
    }
  }

  /// Chỉ có một tab mặc định thì ghi như cũ, không cần trường `tabs`.
  Map<String, dynamic> toJson() => {
        'title': title,
        'body': body,
        'content': content,
        if (tabs.length > 1 || tabs.first.name != 'Tab 1')
          'tabs': [for (final t in tabs) t.toJson()],
      };
}

/// Tên file (không đuôi) ứng với một tiêu đề.
String fileBase(String title) {
  var name = title
      .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), ' ')
      .trim()
      .replaceFirst(RegExp(r'^\.+'), '');
  if (name.length > 60) name = name.substring(0, 60).trim();
  return name.isEmpty ? 'Chưa đặt tên' : name;
}

/// Phần thư mục của đường dẫn, kèm dấu "/" ("" nếu ở ngoài cùng).
String _dirOf(String path) => path.substring(0, path.lastIndexOf('/') + 1);

String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

/// Tên file bỏ thư mục, đuôi và số chống trùng.
String _strip(String path) => _nameOf(path)
    .substring(0, _nameOf(path).length - extension.length)
    .replaceFirst(RegExp(r' \(\d+\)$'), '');

/// Đổi đường dẫn tương đối kiểu HTML (so với file [from]) thành đường dẫn tính
/// từ thư mục gốc. "/" ở đầu là tính từ gốc. Null nếu đi ra ngoài thư mục gốc.
String? resolvePath(String path, String? from) {
  final parts = <String>[
    if (!path.startsWith('/') && from != null)
      ..._dirOf(from).split('/').where((p) => p.isNotEmpty),
  ];
  for (final part in path.split('/')) {
    if (part == '..') {
      if (parts.isEmpty) return null;
      parts.removeLast();
    } else if (part != '.' && part.isNotEmpty) {
      parts.add(part);
    }
  }
  return parts.join('/');
}

/// Chiều ngược của [resolvePath]: liên kết đặt trong file [from] trỏ tới [to].
String relativeLink(String to, String? from) {
  final base = from == null
      ? <String>[]
      : _dirOf(from).split('/').where((p) => p.isNotEmpty).toList();
  final parts = to.split('/');
  var same = 0;
  while (same < base.length &&
      same < parts.length - 1 &&
      base[same] == parts[same]) {
    same++;
  }
  return [
    for (var i = same; i < base.length; i++) '..',
    ...parts.skip(same),
  ].join('/');
}

/// Để so hai tên: không kể hoa thường, dấu dựng sẵn hay tổ hợp.
String matchKey(String text) => unorm.nfd(text.toLowerCase());

/// Để tìm kiếm: bỏ luôn dấu tiếng Việt.
String fold(String text) => matchKey(text)
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
    .replaceAll('đ', 'd');

/// Tên file bỏ thư mục và đuôi.
String linkName(String path) {
  final name = _nameOf(path);
  return name.toLowerCase().endsWith(extension)
      ? name.substring(0, name.length - extension.length)
      : name;
}

/// Mỗi tài liệu là một file .sdoc trong thư mục người dùng chọn.
class DocStore {
  DocStore({this.onError});

  final void Function(String message)? onError;
  final _dirty = <Doc>{};
  Timer? _timer;
  Future<void> _queue = Future.value();

  Future<bool> hasFolder() async =>
      await folderChannel.invokeMethod<bool>('hasFolder') ?? false;

  Future<bool> pickFolder() async =>
      await folderChannel.invokeMethod<bool>('pickFolder') ?? false;

  Future<String?> takeLaunchFile() =>
      folderChannel.invokeMethod<String>('takeLaunchFile');

  Future<void> backToDrive() =>
      folderChannel.invokeMethod<void>('backToDrive');

  Future<List<Map<dynamic, dynamic>>> _list() async =>
      (await folderChannel.invokeListMethod<Map<dynamic, dynamic>>(
          'list', {'recursive': true}))!;

  /// Tên các file mở gần đây, mới nhất trước. Null nếu chưa từng ghi.
  Future<List<String>?> _recent() async =>
      (await SharedPreferences.getInstance()).getStringList('recent');

  Future<void> _saveRecent(List<String> names) async =>
      (await SharedPreferences.getInstance())
          .setStringList('recent', names.take(maxRecent).toList());

  /// Đưa file lên đầu danh sách gần đây.
  Future<void> remember(String name) async => _saveRecent([
        name,
        ...?(await _recent())?.where((n) => n != name),
      ]);

  /// Đọc một file. File hỏng trả về null và được giữ nguyên.
  Future<Doc?> open(String name) async {
    try {
      final text =
          await folderChannel.invokeMethod<String>('read', {'name': name});
      final doc = Doc.fromJson(jsonDecode(text!) as Map<String, dynamic>,
          file: name);
      // Đổi tên file ở Drive thì tiêu đề đổi theo.
      final base = _strip(name);
      if (base != _strip('${fileBase(doc.title)}$extension')) {
        doc.title = base;
      }
      return doc;
    } catch (_) {
      onError?.call('Không đọc được $name');
      return null;
    }
  }

  /// Chỉ các file mở gần đây. File đã xóa hoặc đổi tên thì không hiện.
  Future<List<Doc>> load() async {
    await flush();
    final files = [
      for (final f in await _list())
        if (f['dir'] != true && (f['name'] as String).endsWith(extension)) f
    ]..sort((a, b) => (b['modified'] as int).compareTo(a['modified'] as int));
    final names = [for (final f in files) f['name'] as String];
    var recent = await _recent();
    if (recent == null) {
      // Lần đầu: lấy các file mới sửa nhất.
      recent = names.take(maxRecent).toList();
      await _saveRecent(recent);
    }
    return [
      for (final name in recent)
        if (names.contains(name)) await open(name),
    ].nonNulls.toList();
  }

  /// Ghi sau một nhịp ngắn để không ghi theo từng phím gõ.
  void schedule(Doc doc) {
    _dirty.add(doc);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), flush);
  }

  /// Ghi ngay mọi thay đổi còn chờ.
  Future<void> flush() {
    _timer?.cancel();
    return _queue = _queue.then((_) async {
      for (final doc in _dirty.toList()) {
        _dirty.remove(doc);
        try {
          await _write(doc);
        } on PlatformException catch (e) {
          _dirty.add(doc); // thử lại ở lần ghi sau
          onError?.call('Chưa lưu được: ${e.message}');
        }
      }
    });
  }

  Future<void> _write(Doc doc) async {
    final taken = {
      for (final f in await _list()) (f['name'] as String).toLowerCase()
    };
    final base = fileBase(doc.title);
    var current = doc.file;
    // File đã bị xóa hay đổi tên ở nơi khác thì tạo file mới.
    if (current != null && !taken.contains(current.toLowerCase())) {
      current = null;
    }
    var target = current;
    // Tài liệu ở thư mục con thì lưu tại chỗ.
    final dir = doc.file == null ? '' : _dirOf(doc.file!);
    if (current == null || _strip(current) != _strip('$base$extension')) {
      target = '$dir$base$extension';
      for (var i = 1;
          taken.contains(target!.toLowerCase()) &&
              target.toLowerCase() != current?.toLowerCase();
          i++) {
        target = '$dir$base ($i)$extension';
      }
      if (current != null && current != target) {
        await folderChannel
            .invokeMethod('rename', {'name': current, 'to': _nameOf(target)});
        final recent = await _recent();
        if (recent != null) {
          await _saveRecent(
              [for (final n in recent) n == current ? target : n]);
        }
      }
    }
    doc.file = target;
    await folderChannel.invokeMethod(
        'write', {'name': target, 'text': jsonEncode(doc.toJson())});
  }

  /// Đường dẫn mọi tài liệu, để gợi ý khi chèn liên kết.
  Future<List<String>> files() async {
    await flush();
    return [
      for (final f in await _list())
        if (f['dir'] != true && (f['name'] as String).endsWith(extension))
          f['name'] as String
    ]..sort((a, b) => fold(a).compareTo(fold(b)));
  }

  /// Tài liệu mà liên kết [link] đặt trong file [from] trỏ tới, null nếu không có.
  Future<Doc?> findLink(String link, String? from) async {
    final path = resolvePath(link, from);
    if (path == null) return null;
    final names = await files();
    // Ưu tiên đúng từng ký tự; sau đó bỏ qua hoa thường và kiểu mã hóa dấu.
    final name = names.contains(path)
        ? path
        : names.where((n) => matchKey(n) == matchKey(path)).firstOrNull;
    return name == null ? null : open(name);
  }

  Future<void> delete(Doc doc) async {
    _dirty.remove(doc);
    await _queue;
    if (doc.file != null) {
      await folderChannel.invokeMethod('delete', {'name': doc.file});
    }
  }

  /// Chuyển tài liệu của bản cũ (lưu trong app) sang thư mục chung.
  /// Chỉ bỏ bản cũ của tài liệu nào đã ghi xong.
  Future<void> migrate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('docs');
    if (raw == null) return;
    final List<dynamic> left;
    try {
      left = jsonDecode(raw) as List;
    } catch (_) {
      return; // dữ liệu hỏng: để nguyên
    }
    while (left.isNotEmpty) {
      final doc = Doc.fromJson(left.last as Map<String, dynamic>);
      await _write(doc);
      await remember(doc.file!);
      left.removeLast();
      await prefs.setString('docs', jsonEncode(left));
    }
    await prefs.remove('docs');
  }
}
