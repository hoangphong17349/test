"""Chép phần Android riêng vào dự án do `flutter create` sinh ra."""
import pathlib
import shutil

out = pathlib.Path('android/app/src/main/kotlin/com/example/soan_thao')
for f in pathlib.Path('native').glob('*.kt'):
    (out / f.name).write_text(f.read_text().replace('package PACKAGE', 'package com.example.soan_thao'))

# Icon app: ghi đè icon mặc định của Flutter.
shutil.copytree('native/res', 'android/app/src/main/res', dirs_exist_ok=True)

# Tên hiện dưới icon.
manifest = pathlib.Path('android/app/src/main/AndroidManifest.xml')
text = manifest.read_text(encoding='utf-8')
assert 'android:label="soan_thao"' in text
manifest.write_text(text.replace('android:label="soan_thao"', 'android:label="Soạn thảo"'), encoding='utf-8')
