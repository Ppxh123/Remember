package io.github.ppxh123.remember

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class DateImageActions(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.ppxh123.remember/date_images")
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null
    private var writing = false

    init {
        channel.setMethodCallHandler { call, result ->
            val action = call.method
            if (action != "share" && action != "save") {
                result.notImplemented()
            } else {
                val bytes = call.arguments as? ByteArray
                if (writing || pendingSave != null || bytes == null || bytes.isEmpty() ||
                    bytes.size > 16 * 1024 * 1024) {
                    result.error("image_unavailable", null, null)
                } else if (action == "share") {
                    share(bytes, result)
                } else if (Build.VERSION.SDK_INT < 29 &&
                    activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                    pendingSave = bytes to result
                    activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), savePermissionRequest)
                } else {
                    save(bytes, result)
                }
            }
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != savePermissionRequest) return
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) save(bytes, result)
        else result.error("permission_denied", null, null)
    }

    private fun share(bytes: ByteArray, result: MethodChannel.Result) {
        writing = true
        Thread {
            var file: File? = null
            try {
                val directory = File(activity.cacheDir, "date_shares")
                check(directory.isDirectory || directory.mkdirs())
                val previousDay = System.currentTimeMillis() - 24 * 60 * 60 * 1000
                directory.listFiles()?.filter { it.extension == "png" && it.lastModified() < previousDay }
                    ?.forEach { it.delete() }
                val prepared = File.createTempFile("Remember-", ".png", directory)
                file = prepared
                prepared.writeBytes(bytes)
                val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.date_images", prepared)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    clipData = ClipData.newUri(activity.contentResolver, "莫忘日期卡片", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.runOnUiThread {
                    writing = false
                    try {
                        activity.startActivity(Intent.createChooser(intent, null))
                        result.success(null)
                    } catch (_: Exception) {
                        prepared.delete()
                        result.error("share_unavailable", null, null)
                    }
                }
            } catch (_: Exception) {
                file?.delete()
                activity.runOnUiThread {
                    writing = false
                    result.error("share_unavailable", null, null)
                }
            }
        }.start()
    }

    private fun save(bytes: ByteArray, result: MethodChannel.Result) {
        writing = true
        Thread {
            val resolver = activity.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "Remember-${System.currentTimeMillis()}.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                if (Build.VERSION.SDK_INT >= 29) {
                    put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Remember")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val saved = runCatching {
                val uri = checkNotNull(resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
                try {
                    checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
                    if (Build.VERSION.SDK_INT >= 29) {
                        values.clear()
                        values.put(MediaStore.Images.Media.IS_PENDING, 0)
                        check(resolver.update(uri, values, null, null) == 1)
                    }
                } catch (error: Exception) {
                    resolver.delete(uri, null, null)
                    throw error
                }
            }.isSuccess
            activity.runOnUiThread {
                writing = false
                if (saved) result.success(null) else result.error("save_failed", null, null)
            }
        }.start()
    }

    fun dispose() {
        pendingSave?.second?.error("cancelled", null, null)
        pendingSave = null
        channel.setMethodCallHandler(null)
    }

    private companion object {
        const val savePermissionRequest = 20547
    }
}

