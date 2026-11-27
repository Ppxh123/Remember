package io.github.ppxh123.remember

import android.app.Activity
import android.content.Intent
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class BackupDestination(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.ppxh123.remember/backup")
    private var request: DocumentRequest? = null
    private var copying = false
    private var disposed = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "cacheDirectory" -> result.success(activity.cacheDir.path)
                "save" -> chooseDocument(call.arguments as? String, false, result)
                "open" -> chooseDocument(call.arguments as? String, true, result)
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun chooseDocument(path: String?, importing: Boolean, result: MethodChannel.Result) {
        if (request != null || path == null) {
            result.error("save_unavailable", null, null)
            return
        }
        try {
            val file = File(path).canonicalFile
            check(file.path.startsWith(activity.cacheDir.canonicalPath + File.separator))
            check(file.extension == "remember")
            check(if (importing) file.parentFile?.isDirectory == true && !file.exists() else file.isFile)
            request = DocumentRequest(file, importing, result)
            val intent = Intent(
                if (importing) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT
            ).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = if (importing) "*/*" else "application/octet-stream"
                if (!importing) putExtra(Intent.EXTRA_TITLE, file.name)
            }
            activity.startActivityForResult(intent, requestCode)
        } catch (_: Exception) {
            request = null
            result.error("save_unavailable", null, null)
        }
    }

    fun onActivityResult(code: Int, result: Int, data: Intent?) {
        if (code != requestCode) return
        val pending = request ?: return
        val uri = data?.data
        if (result != Activity.RESULT_OK || uri == null) {
            request = null
            pending.result.success(if (pending.importing) null else false)
            return
        }

        copying = true
        Thread {
            val resolver = activity.contentResolver
            var importedName: String? = null
            val failure = try {
                if (pending.importing) {
                    importedName = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "备份文件"
                    val input = checkNotNull(resolver.openInputStream(uri))
                    input.use { source -> pending.file.outputStream().use { source.copyTo(it) } }
                } else {
                    val output = checkNotNull(resolver.openOutputStream(uri, "w"))
                    output.use { out -> pending.file.inputStream().use { it.copyTo(out) } }
                }
                null
            } catch (_: Exception) {
                if (pending.importing) {
                    pending.file.delete()
                    "open_failed"
                } else {
                    val removed = try {
                        DocumentsContract.deleteDocument(resolver, uri)
                    } catch (_: Exception) {
                        false
                    }
                    if (removed) "save_failed" else "incomplete_document"
                }
            }
            activity.runOnUiThread {
                request = null
                copying = false
                if (disposed) {
                    pending.file.delete()
                    pending.file.parentFile?.delete()
                } else if (failure == null) {
                    pending.result.success(if (pending.importing) importedName else true)
                } else {
                    pending.result.error(failure, null, null)
                }
            }
        }.start()
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        if (!copying) {
            request?.let { it.result.success(if (it.importing) null else false) }
            request = null
        }
    }

    private data class DocumentRequest(
        val file: File,
        val importing: Boolean,
        val result: MethodChannel.Result
    )

    private companion object {
        const val requestCode = 20542
    }
}
