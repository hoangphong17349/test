package com.example.soan_thao

import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Gửi bản sao tài liệu sang app Drive. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "drive_sync")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val extras = Bundle().apply {
                        putString("name", call.argument<String>("name"))
                        putString("text", call.argument<String>("text"))
                    }
                    val reply = contentResolver.call(
                        Uri.parse("content://com.example.drive.inbox"),
                        "save", call.argument<String>("id"), extras
                    )
                    result.success(reply?.getBoolean("ok") == true)
                } catch (e: Exception) {
                    // Chưa cài Drive hoặc máy chặn: bỏ qua, lần sau gửi lại.
                    result.success(false)
                }
            }
    }
}
