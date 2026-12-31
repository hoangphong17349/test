"""Chèn phần Android riêng vào dự án do `flutter create` sinh ra."""
import pathlib
import shutil

main = pathlib.Path('android/app/src/main')
shutil.copy('native/MainActivity.kt', main / 'kotlin/com/example/soan_thao/MainActivity.kt')

manifest = main / 'AndroidManifest.xml'
text = manifest.read_text()
assert '<queries>' in text
manifest.write_text(text.replace(
    '<queries>',
    '<queries>\n        <provider android:authorities="com.example.drive.inbox" />', 1))
