package PACKAGE

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Đọc, ghi file trong thư mục người dùng chọn. "name" là đường dẫn tính từ thư mục đó.
 * File này giống hệt nhau ở 2 repo (Soạn thảo và Drive).
 */
class FolderChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val prefs = activity.getSharedPreferences("folder", Context.MODE_PRIVATE)
    private val resolver = activity.contentResolver
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var picking: MethodChannel.Result? = null
    val channel = MethodChannel(messenger, "folder")

    private class Entry(val id: String, val name: String, val isDir: Boolean,
                        val size: Long, val modified: Long)

    private fun tree(): Uri? {
        val uri = prefs.getString("tree", null)?.let(Uri::parse) ?: return null
        val granted = resolver.persistedUriPermissions.any { it.uri == uri && it.isWritePermission }
        return if (granted) uri else null
    }

    private fun fileUri(tree: Uri, id: String) =
        DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun children(tree: Uri, id: String): List<Entry> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
        val found = mutableListOf<Entry>()
        val cursor = resolver.query(uri, columns, null, null, null)
            ?: throw IllegalStateException("Không đọc được thư mục")
        cursor.use {
            while (it.moveToNext()) {
                val name = it.getString(1) ?: continue
                if (name.startsWith(".")) continue
                found.add(Entry(it.getString(0), name, it.getString(2) == Document.MIME_TYPE_DIR,
                    it.getLong(3), it.getLong(4)))
            }
        }
        return found
    }

    private fun join(dir: String, name: String) = if (dir.isEmpty()) name else "$dir/$name"

    /** Mã của file hoặc thư mục theo đường dẫn, null nếu không có. */
    private fun find(tree: Uri, path: String): String? {
        var id = DocumentsContract.getTreeDocumentId(tree)
        for (part in path.split('/').filter { it.isNotEmpty() }) {
            id = children(tree, id).firstOrNull { it.name == part }?.id ?: return null
        }
        return id
    }

    private fun need(tree: Uri, path: String) =
        find(tree, path) ?: throw IllegalStateException("Không tìm thấy $path")

    private fun list(tree: Uri, dir: String, recursive: Boolean): List<Map<String, Any>> {
        val found = mutableListOf<Map<String, Any>>()
        fun walk(id: String, prefix: String) {
            for (e in children(tree, id)) {
                val path = join(prefix, e.name)
                found.add(mapOf("name" to path, "dir" to e.isDir,
                    "size" to e.size, "modified" to e.modified))
                if (recursive && e.isDir) walk(e.id, path)
            }
        }
        walk(need(tree, dir), dir)
        return found
    }

    private fun mime(name: String) = MimeTypeMap.getSingleton()
        .getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
        ?: "application/octet-stream"

    /** Tạo mới trong thư mục [dir]; trùng tên thì hệ thống tự thêm số. */
    private fun create(tree: Uri, dir: String, name: String, type: String): Pair<Uri, String> {
        val uri = DocumentsContract.createDocument(
            resolver, fileUri(tree, need(tree, dir)), type, name)
            ?: throw IllegalStateException("Không tạo được $name")
        val actual = resolver.query(uri, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: name
        return uri to join(dir, actual)
    }

    /** Trả về đường dẫn thư mục, tạo những cấp còn thiếu. */
    private fun mkdirs(tree: Uri, path: String): String {
        var done = ""
        for (part in path.split('/').filter { it.isNotEmpty() }) {
            val next = join(done, part)
            val exists = children(tree, need(tree, done)).any { it.name == part && it.isDir }
            done = if (exists) next else create(tree, done, part, Document.MIME_TYPE_DIR).second
        }
        return done
    }

    private fun writeText(uri: Uri, text: String) =
        resolver.openOutputStream(uri, "wt")!!.use { it.write(text.toByteArray()) }

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "hasFolder" -> result.success(tree() != null)
            "pickFolder" -> {
                picking?.success(false)
                picking = result
                activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), REQUEST)
            }
            "open" -> io.execute {
                try {
                    val tree = tree()!!
                    val name = call.argument<String>("name")!!
                    val uri = fileUri(tree, need(tree, name))
                    main.post { result.success(view(uri, mime(name))) }
                } catch (e: Exception) {
                    main.post { result.error("folder", e.message, null) }
                }
            }
            "list", "read", "write", "create", "mkdir", "import", "rename", "move", "delete" -> io.execute {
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

    /** Mở bằng app khác; false nếu máy không có app đọc loại file này. */
    private fun view(uri: Uri, type: String) = try {
        activity.startActivity(Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        true
    } catch (e: Exception) {
        false
    }

    private fun file(call: MethodCall): Any? {
        val tree = tree() ?: throw IllegalStateException("Chưa chọn thư mục")
        if (call.method == "list") {
            return list(tree, call.argument<String>("dir") ?: "",
                call.argument<Boolean>("recursive") ?: false)
        }
        val name = call.argument<String>("name")!!
        val dir = name.substringBeforeLast('/', "")
        val base = name.substringAfterLast('/')
        return when (call.method) {
            "write" -> {
                val uri = find(tree, name)?.let { fileUri(tree, it) }
                    ?: create(tree, mkdirs(tree, dir), base, "application/octet-stream").first
                writeText(uri, call.argument<String>("text")!!)
                null
            }
            "create" -> {
                val (uri, path) = create(tree, dir, base, "application/octet-stream")
                writeText(uri, call.argument<String>("text")!!)
                path
            }
            "mkdir" -> mkdirs(tree, name)
            "import" -> {
                val (uri, path) = create(tree, dir, base, mime(base))
                try {
                    File(call.argument<String>("source")!!).inputStream().use { input ->
                        resolver.openOutputStream(uri, "wt")!!.use { input.copyTo(it) }
                    }
                } catch (e: Exception) {
                    DocumentsContract.deleteDocument(resolver, uri) // bỏ bản chép dở
                    throw e
                }
                path
            }
            "read" -> resolver.openInputStream(fileUri(tree, need(tree, name)))!!
                .use { it.readBytes().decodeToString() }
            "rename" -> {
                val uri = fileUri(tree, need(tree, name))
                val to = call.argument<String>("to")!!
                val taken = children(tree, need(tree, dir)).any { it.name.equals(to, true) }
                if (taken && !base.equals(to, true)) throw IllegalStateException("Đã có tên này")
                DocumentsContract.renameDocument(resolver, uri, to)
                null
            }
            "move" -> {
                val to = call.argument<String>("to")!!
                if (to == name || to.startsWith("$name/"))
                    throw IllegalStateException("Không thể chuyển thư mục vào chính nó")
                if (children(tree, need(tree, to)).any { it.name.equals(base, true) })
                    throw IllegalStateException("Nơi đến đã có tên này")
                DocumentsContract.moveDocument(resolver, fileUri(tree, need(tree, name)),
                    fileUri(tree, need(tree, dir)), fileUri(tree, need(tree, to)))
                    ?: throw IllegalStateException("Không chuyển được $base")
                null
            }
            else -> {
                DocumentsContract.deleteDocument(resolver, fileUri(tree, need(tree, name)))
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
