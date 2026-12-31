"""Chép phần Android riêng vào dự án do `flutter create` sinh ra."""
import pathlib

out = pathlib.Path('android/app/src/main/kotlin/com/example/soan_thao')
for f in pathlib.Path('native').glob('*.kt'):
    (out / f.name).write_text(f.read_text().replace('package PACKAGE', 'package com.example.soan_thao'))
