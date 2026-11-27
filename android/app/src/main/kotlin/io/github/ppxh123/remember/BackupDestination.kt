package io.github.ppxh123.remember

import android.app.Activity
import android.content.Intent
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class BackupDestination(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.ppxh123.remember/backup")
    private var request: ExportRequest? = null
    private var copying = false
    private var disposed = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "cacheDirectory" -> result.success(activity.cacheDir.path)
                "save" -> chooseDocument(call.arguments as? String, result)
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun chooseDocument(path: String?, result: MethodChannel.Result) {
        if (request != null || path == null) {
            result.error("save_unavailable", null, null)
            return
        }
        try {
            val file = File(path).canonicalFile
            check(file.path.startsWith(activity.cacheDir.canonicalPath + File.separator))
            check(file.isFile && file.extension == "remember")
            request = ExportRequest(file, result)
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_TITLE, file.name)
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
            pending.result.success(false)
            return
        }

        copying = true
        Thread {
            val resolver = activity.contentResolver
            val failure = try {
                val output = checkNotNull(resolver.openOutputStream(uri, "w"))
                output.use { out -> pending.file.inputStream().use { it.copyTo(out) } }
                null
            } catch (_: Exception) {
                val removed = try {
                    DocumentsContract.deleteDocument(resolver, uri)
                } catch (_: Exception) {
                    false
                }
                if (removed) "save_failed" else "incomplete_document"
            }
            activity.runOnUiThread {
                request = null
                copying = false
                if (disposed) {
                    pending.file.delete()
                    pending.file.parentFile?.delete()
                } else if (failure == null) {
                    pending.result.success(true)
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
            request?.result?.success(false)
            request = null
        }
    }

    private data class ExportRequest(val file: File, val result: MethodChannel.Result)

    private companion object {
        const val requestCode = 20542
    }
}
