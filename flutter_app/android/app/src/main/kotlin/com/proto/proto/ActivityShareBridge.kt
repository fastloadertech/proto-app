package com.proto.proto

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.ContentValues
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Saves the rendered PNG through MediaStore and shares only after an explicit tap. */
class ActivityShareBridge(private val activity: Activity, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "com.proto.proto/activity_share")
            .setMethodCallHandler { call, result ->
                if (call.method !in setOf("save", "share", "copy", "instagramStory")) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    result.error("UNSUPPORTED", "Saving images requires Android 10 or newer.", null)
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name")
                if (bytes == null || bytes.isEmpty() || name == null ||
                    !name.matches(Regex("[A-Za-z0-9_-]+\\.png"))) {
                    result.error("INVALID_IMAGE", "The PNG or file name is invalid.", null)
                    return@setMethodCallHandler
                }
                val appId = call.argument<String>("appId").orEmpty()
                if (call.method == "instagramStory" && !appId.matches(Regex("[0-9]+"))) {
                    result.error("CONFIG_REQUIRED", "A Meta App ID is required for Instagram Stories.", null)
                    return@setMethodCallHandler
                }
                if (call.method == "instagramStory") {
                    val probe = Intent("com.instagram.share.ADD_TO_STORY").apply {
                        setPackage("com.instagram.android")
                        type = "image/png"
                    }
                    if (probe.resolveActivity(activity.packageManager) == null) {
                        result.error("INSTAGRAM_UNAVAILABLE",
                            "Instagram Stories cannot handle a PNG sticker on this device.", null)
                        return@setMethodCallHandler
                    }
                }
                try {
                    val uri = saveImage(bytes, name)
                    when (call.method) {
                        "share" -> share(uri)
                        "copy" -> {
                            val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE)
                                as ClipboardManager
                            clipboard.setPrimaryClip(ClipData.newUri(activity.contentResolver,
                                "Proto activity sticker", uri))
                        }
                        "instagramStory" -> {
                            val backgroundBytes = call.argument<ByteArray>("backgroundBytes")
                            val background = if (backgroundBytes != null && backgroundBytes.isNotEmpty())
                                saveImage(backgroundBytes,
                                    "Proto_Story_${System.currentTimeMillis()}.png") else null
                            val story = Intent("com.instagram.share.ADD_TO_STORY").apply {
                                setPackage("com.instagram.android")
                                type = "image/png"
                                putExtra("source_application", appId)
                                putExtra("interactive_asset_uri", uri)
                                if (background != null) setDataAndType(background, "image/png")
                                else {
                                    putExtra("top_background_color", "#10110F")
                                    putExtra("bottom_background_color", "#10110F")
                                }
                                clipData = ClipData.newRawUri("Proto sticker", uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            try {
                                activity.grantUriPermission("com.instagram.android", uri,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                if (background != null) activity.grantUriPermission(
                                    "com.instagram.android", background,
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                activity.startActivity(story)
                            } catch (error: Exception) {
                                runCatching { activity.contentResolver.delete(uri, null, null) }
                                if (background != null) runCatching {
                                    activity.contentResolver.delete(background, null, null)
                                }
                                result.error("INSTAGRAM_HANDOFF_FAILED",
                                    error.message ?: "Instagram Stories did not open.", null)
                                return@setMethodCallHandler
                            }
                        }
                    }
                    result.success(if (call.method == "instagramStory")
                        "handoff_opened" else uri.toString())
                } catch (error: Exception) {
                    result.error("EXPORT_FAILED", error.message ?: "Image export failed", null)
                }
            }
    }

    private fun saveImage(bytes: ByteArray, name: String): Uri {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH,
                Environment.DIRECTORY_PICTURES + "/Proto")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = activity.contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore did not create the image")
        try {
            resolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Image output stream was unavailable")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            return uri
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    private fun share(uri: Uri) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri("Proto activity", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(send, "Share Proto activity"))
    }
}
