package com.example.soan_thao

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var folder: FolderChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val folder = FolderChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        this.folder = folder
        folder.channel.setMethodCallHandler { call, result ->
            if (call.method == "takeLaunchFile") {
                // Mở lại từ danh sách gần đây thì không mở file cũ nữa.
                val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
                result.success(if (old) null else intent.getStringExtra("file"))
                intent.removeExtra("file")
            } else if (call.method == "backToDrive") {
                // Đưa app Drive (đang ở đúng thư mục cũ) trở lại phía trước.
                packageManager.getLaunchIntentForPackage("com.example.drive")
                    ?.let(::startActivity)
                result.success(null)
            } else if (!folder.handle(call, result)) {
                result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        folder?.onActivityResult(requestCode, resultCode, data)
    }
}
