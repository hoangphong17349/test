# Soạn thảo

App soạn thảo văn bản (Flutter, Android). Phiên bản 0.14.0. Đi cùng app quản lý file: repo `hoangphong17349/Drive` (0.8.0).

Tải APK mới nhất: https://github.com/hoangphong17349/test/releases/download/apk/soan-thao.apk

## Cách làm việc với chủ repo (đọc trước)

- Trả lời tiếng Việt (xưng t, gọi m), ngắn gọn.
- Giải thích mọi từ tiếng Anh ngay khi xuất hiện, dạng: từ (giải thích). Không kẻ bảng.
- Khi chủ repo bảo **đang thảo luận** thì không code, chờ "code đi".
- Đẩy thẳng nhánh `main`. Sau khi đẩy, chờ build xanh rồi gửi link APK ngay trong cuộc trò chuyện.
- Mỗi lần sửa app thì tăng `version` trong `pubspec.yaml`.
- Thêm hay sửa tính năng, cấu trúc, cách làm việc thì **cập nhật README.md luôn** trong cùng lần đẩy (cả repo nào bị ảnh hưởng).
- **KHÔNG tạo, thay hay xóa `signing/debug.keystore`** (2 app dùng chung, đổi là không cài đè được). Khóa công khai, chỉ để test.

## Tính năng

- Tạo, sửa, xóa, tự lưu. Danh sách chính chỉ hiện 10 file mở gần đây, menu ⋮ có Xóa.
- Tiêu đề, đậm, nghiêng, gạch chân, gạch ngang, màu chữ, đường kẻ ngang (dày 2.5), ghi chú, LaTeX (chạm để sửa), thanh kéo nhanh theo tiêu đề.
- Danh sách chấm, số, checkbox, thụt sâu (96). Chạm số đầu nhóm: "Đánh số tiếp" / "Bắt đầu từ 1".
- Xóa lùi ở đầu dòng danh sách: lần 1 bỏ số, vẫn thụt; lần 2 bỏ thụt; lần 3 mới nối lên dòng trên. Chỉ đổi dòng đó.
- Liên kết giữa tài liệu bằng đường dẫn tương đối kiểu HTML theo tên file (không còn ID). Chèn: gõ tên, gợi ý hiện ngay (không cần dấu), chạm là chèn; chữ hiện ra là chữ bôi đen, không thì tên file. Chạm liên kết: hỏi trước (Mở, Đổi file, Gỡ liên kết); mất file thì Chọn lại file. Xóa rồi nhập lại cùng tên, cùng chỗ vẫn chạy; đổi tên hay di chuyển file đích thì đứt.
- Tài liệu mở từ Drive: quay lại thì về app Drive. Mở trong Soạn thảo thì quay lại danh sách.
- Tab trong tài liệu: thanh ở đáy có ‹ ›, danh sách tab, +, di chuyển lên/xuống, xóa. Chưa có đổi tên tab.

## Dữ liệu

- Mỗi tài liệu là một file `.sdoc` (JSON) trong thư mục người dùng chọn, kể cả thư mục con: `title`, `body` (chữ thuần), `content` (Delta của Quill, tab đầu), `tabs` (chỉ khi khác một "Tab 1").
- Đánh dấu đếm tiếp: thuộc tính dòng `listcont`. Nhúng riêng: `divider`, `latex`, `note`, `doclink` (`đường dẫn tương đối|chữ hiện`).
- File cũ phải luôn đọc được.

## Cấu trúc

- `lib/main.dart`: giao diện, tab, nhúng
- `lib/doc_store.dart`: lưu file, đường dẫn liên kết, tab
- `lib/links.dart`: hộp gợi ý và bảng hỏi của liên kết
- `lib/list_number.dart`: đánh số, xóa lùi, khoảng thụt
- `lib/fast_scroll.dart`: thanh kéo nhanh
- `native/FolderChannel.kt`: đọc ghi thư mục, **giống hệt** bản bên repo Drive (sửa thì sửa cả hai)
- `native/patch.py`: chép code Android, icon, tên app vào dự án do `flutter create` sinh ra
- `test/`: bài kiểm thử

## Build và lưu ý kỹ thuật

- `.github/workflows/build.yml`: analyze, test, build APK, đăng lên release `apk`.
- Môi trường của Claude không có Flutter và bị chặn pub.dev: kiểm thử bằng GitHub Actions (`gh run watch`, `gh run view --log-failed`). Cần đọc mã flutter_quill thì clone `singerdmx/flutter-quill`.
- `customStyles` phải lấy `context` bên trong Scaffold, nếu không chữ danh sách thành đỏ.
- `formatText` kiểu khối với độ dài 1 lan sang dòng dưới; dùng độ dài 0.

## Chưa xác nhận trên máy thật

Quay về Drive (0.12.1), tab, liên kết theo tên file, di chuyển file (Drive), xóa lùi ở giữa danh sách (0.11.5).
