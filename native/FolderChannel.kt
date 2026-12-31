package PACKAGE

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Đọc, ghi các file .sdoc trong thư mục người dùng chọn. */
class FolderChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val prefs = activity.getSharedPreferences("folder", Context.MODE_PRIVATE)
    private val resolver = activity.contentResolver
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var picking: MethodChannel.Result? = null
    val channel = MethodChannel(messenger, "folder")

    private class Entry(val id: String, val name: String, val size: Long, val modified: Long)

    private fun tree(): Uri? {
        val uri = prefs.getString("tree", null)?.let(Uri::parse) ?: return null
        val granted = resolver.persistedUriPermissions.any { it.uri == uri && it.isWritePermission }
        return if (granted) uri else null
    }

    private fun folderUri(tree: Uri) = DocumentsContract.buildDocumentUriUsingTree(
        tree, DocumentsContract.getTreeDocumentId(tree))

    private fun fileUri(tree: Uri, id: String) =
        DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun entries(tree: Uri): List<Entry> {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree, DocumentsContract.getTreeDocumentId(tree))
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
        val found = mutableListOf<Entry>()
        val cursor = resolver.query(children, columns, null, null, null)
            ?: throw IllegalStateException("Không đọc được thư mục")
        cursor.use {
            while (it.moveToNext()) {
                val name = it.getString(1) ?: continue
                if (name.endsWith(".sdoc")) {
                    found.add(Entry(it.getString(0), name, it.getLong(2), it.getLong(3)))
                }
            }
        }
        return found
    }

    private fun find(tree: Uri, name: String) =
        entries(tree).firstOrNull { it.name == name }?.let { fileUri(tree, it.id) }

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "hasFolder" -> result.success(tree() != null)
            "pickFolder" -> {
                picking?.success(false)
                picking = result
                activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST)
            }
            "list", "read", "write", "rename", "delete" -> io.execute {
                try {
                    val value = file(call)
                    main.post { result.success(value) }
                } catch (e: Exception) {
                    main.post { result.error("folder", e.message, null) }
                }
            }
            else -> return false
        }
        return true
    }

    private fun file(call: MethodCall): Any? {
        val tree = tree() ?: throw IllegalStateException("Chưa chọn thư mục")
        if (call.method == "list") {
            return entries(tree).map {
                mapOf("name" to it.name, "size" to it.size, "modified" to it.modified)
            }
        }
        val name = call.argument<String>("name")!!
        if (call.method == "write") {
            val uri = find(tree, name) ?: DocumentsContract.createDocument(
                resolver, folderUri(tree), "application/octet-stream", name)!!
            resolver.openOutputStream(uri, "wt")!!.use {
                it.write(call.argument<String>("text")!!.toByteArray())
            }
            return null
        }
        val uri = find(tree, name) ?: throw IllegalStateException("Không tìm thấy $name")
        return when (call.method) {
            "read" -> resolver.openInputStream(uri)!!.use { it.readBytes().decodeToString() }
            "rename" -> {
                DocumentsContract.renameDocument(resolver, uri, call.argument<String>("to")!!)
                null
            }
            else -> {
                DocumentsContract.deleteDocument(resolver, uri)
                null
            }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST) return
        val uri = data?.data
        if (resultCode == Activity.RESULT_OK && uri != null) {
            resolver.takePersistableUriPermission(uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            prefs.edit().putString("tree", uri.toString()).apply()
            picking?.success(true)
        } else {
            picking?.success(false)
        }
        picking = null
    }

    companion object { private const val REQUEST = 4201 }
}
