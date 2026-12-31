# Soạn thảo

App soạn thảo văn bản cơ bản (Flutter, Android).

**Tính năng:** tạo, sửa, xóa, tự lưu; tiêu đề, đậm, nghiêng, gạch chân, gạch ngang, màu chữ, đường kẻ ngang, công thức toán LaTeX (chạm vào công thức để sửa), thanh kéo nhanh nhảy theo tiêu đề.

## Nối với app Drive

Khi rời tài liệu, app gửi bản `.txt` (chữ thuần, mất định dạng) vào thư mục `Docs` của app Drive. Xóa tài liệu ở đây không xóa bản bên Drive. Hai app phải ký cùng một khóa.

## Lấy APK

Tab Actions → Build APK → lần chạy mới nhất có dấu ✅ → Artifacts → `soan-thao-apk`.

## Khóa ký: KHÔNG tạo lại

`signing/debug.keystore` là khóa cố định. **Không tạo mới, thay hay xóa**, nếu không sẽ không cài đè được và người dùng phải gỡ app (mất tài liệu).

Khóa này công khai, chỉ để test. Trước khi phát hành thật, đổi sang khóa bí mật (GitHub Secrets).

## Cấu trúc

- `lib/main.dart`: code của app
- `lib/fast_scroll.dart`: thanh kéo nhanh
- `test/`: bài kiểm thử
- `.github/workflows/build.yml`: build APK
