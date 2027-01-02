# Soạn thảo

App soạn thảo văn bản cơ bản (Flutter, Android).

**Tính năng:** tạo, sửa, xóa, tự lưu; tiêu đề, đậm, nghiêng, gạch chân, gạch ngang, màu chữ, đường kẻ ngang, tab trong tài liệu (trường `tabs` trong file `.sdoc`), danh sách chấm, số (chạm vào số đầu nhóm để đánh số tiếp nhóm trên), checkbox, ghi chú, liên kết giữa các tài liệu bằng ID (trường `id` trong file `.sdoc`), công thức toán LaTeX (chạm vào công thức để sửa), thanh kéo nhanh nhảy theo tiêu đề.

## Thư mục chung với app Drive

Mỗi tài liệu là một file `.sdoc` (JSON giữ đủ định dạng) trong thư mục người dùng chọn (kể cả thư mục con). App chỉ hiện 10 file mở gần đây; Drive chọn cùng thư mục, bấm file để mở trong app này. Code Android ở `native/`.

## Lấy APK

Tải thẳng bản mới nhất: https://github.com/hoangphong17349/test/releases/download/apk/soan-thao.apk

## Khóa ký: KHÔNG tạo lại

`signing/debug.keystore` là khóa cố định. **Không tạo mới, thay hay xóa**, nếu không sẽ không cài đè được và người dùng phải gỡ app (mất tài liệu).

Khóa này công khai, chỉ để test. Trước khi phát hành thật, đổi sang khóa bí mật (GitHub Secrets).

## Cấu trúc

- `lib/main.dart`: giao diện
- `lib/doc_store.dart`: lưu file
- `lib/fast_scroll.dart`: thanh kéo nhanh
- `test/`: bài kiểm thử
- `.github/workflows/build.yml`: build APK
