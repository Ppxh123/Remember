package io.github.ppxh123.remember

import android.Manifest
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID

internal class ShareCard(private val activity: MainActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.ppxh123.remember/share_card")
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null
    private val permissionRequest = 5271

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "share" && call.method != "save") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val png = call.arguments as? ByteArray
            if (png == null || png.isEmpty()) {
                result.error("invalid_image", null, null)
                return@setMethodCallHandler
            }
            if (call.method == "save" && Build.VERSION.SDK_INT < 29 &&
                activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
            ) {
                if (pendingSave != null) {
                    result.error("save_pending", null, null)
                } else {
                    pendingSave = png to result
                    activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), permissionRequest)
                }
                return@setMethodCallHandler
            }
            write(png, call.method == "share", result)
        }
    }

    fun onPermissionResult(requestCode: Int, grants: IntArray) {
        if (requestCode != permissionRequest) return
        val (png, result) = pendingSave ?: return
        pendingSave = null
        if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            write(png, false, result)
        } else {
            result.error("photos_denied", null, null)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pendingSave?.second?.error("activity_closed", null, null)
        pendingSave = null
    }

    private fun write(png: ByteArray, share: Boolean, result: MethodChannel.Result) {
        Thread {
            try {
                if (share) {
                    val directory = File(activity.cacheDir, "share-cards").apply { mkdirs() }
                    val cutoff = System.currentTimeMillis() - 24L * 60 * 60 * 1000
                    directory.listFiles()?.filter { it.lastModified() < cutoff }?.forEach { it.delete() }
                    val file = File(directory, "Remember-${UUID.randomUUID()}.png").apply { writeBytes(png) }
                    val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.share", file)
                    val intent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        clipData = ClipData.newUri(activity.contentResolver, "莫忘", uri)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    activity.runOnUiThread {
                        try {
                            activity.startActivity(Intent.createChooser(intent, "分享卡片"))
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("share_unavailable", null, null)
                        }
                    }
                } else {
                    saveToPhotos(png)
                    activity.runOnUiThread { result.success(null) }
                }
            } catch (_: Exception) {
                activity.runOnUiThread { result.error("image_write_failed", null, null) }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun saveToPhotos(png: ByteArray) {
        val name = "Remember-${UUID.randomUUID()}.png"
        if (Build.VERSION.SDK_INT < 29) {
            val directory = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "Remember")
            directory.mkdirs()
            val file = File(directory, name)
            try {
                file.writeBytes(png)
            } catch (error: IOException) {
                file.delete()
                throw error
            }
            MediaScannerConnection.scanFile(activity, arrayOf(file.path), arrayOf("image/png"), null)
            return
        }
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Remember")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Image destination unavailable")
        try {
            resolver.openOutputStream(uri)?.use { it.write(png) }
                ?: throw IOException("Image destination unavailable")
            val ready = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            if (resolver.update(uri, ready, null, null) != 1) throw IOException("Image publication failed")
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }
}
