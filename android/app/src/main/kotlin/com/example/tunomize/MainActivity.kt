package com.example.tunomize

import android.provider.MediaStore
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        const val OPEN_PLAYER = "com.example.tunomize.OPEN_PLAYER"
        // audio_service uses this action for both notification and media session taps.
        private const val NOTIFICATION_CLICK = "com.ryanheise.audioservice.NOTIFICATION_CLICK"
    }

    private var navigation: MethodChannel? = null

    private fun handlePlayerTap(intent: Intent) {
        if (intent.action != OPEN_PLAYER && intent.action != NOTIFICATION_CLICK) return
        intent.action = null
        navigation?.invokeMethod("openPlayer", null)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handlePlayerTap(intent)
    }

    private var pendingDelete: MethodChannel.Result? = null
    private var retryUri: android.net.Uri? = null
    private val deleteRequest = 4187
    private val writeRequest = 4188
    private var pendingWrite: MethodChannel.Result? = null

    private fun audioUri(path: String): android.net.Uri {
        val audio = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val id = contentResolver.query(audio, arrayOf(MediaStore.Audio.Media._ID),
            "${MediaStore.Audio.Media.DATA} = ?", arrayOf(path), null)?.use {
            if (it.moveToFirst()) it.getLong(0) else null
        } ?: error("File not found in audio library")
        return ContentUris.withAppendedId(audio, id)
    }

    private fun requestWrite(paths: List<String>, result: MethodChannel.Result) {
        if (pendingWrite != null || Build.VERSION.SDK_INT < 29) {
            result.success(false)
            return
        }
        try {
            val uris = paths.map(::audioUri)
            val sender = if (Build.VERSION.SDK_INT >= 30) {
                MediaStore.createWriteRequest(contentResolver, uris).intentSender
            } else {
                try {
                    // Android 10 supplies the consent dialog through the access exception.
                    checkNotNull(contentResolver.openFileDescriptor(uris.single(), "rw")).close()
                    result.success(true)
                    return
                } catch (e: android.app.RecoverableSecurityException) {
                    e.userAction.actionIntent.intentSender
                }
            }
            pendingWrite = result
            startIntentSenderForResult(sender, writeRequest, null, 0, 0, 0)
        } catch (e: Exception) {
            pendingWrite = null
            result.error("write", e.message, null)
        }
    }

    private fun requestDelete(path: String, result: MethodChannel.Result) {
        if (pendingDelete != null) {
            result.error("busy", "Deletion already pending", null)
            return
        }
        try {
            val uri = audioUri(path)
            val sender = if (Build.VERSION.SDK_INT >= 30) {
                MediaStore.createDeleteRequest(contentResolver, listOf(uri)).intentSender
            } else {
                try {
                    check(contentResolver.delete(uri, null, null) == 1)
                    result.success(true)
                    return
                } catch (e: SecurityException) {
                    if (Build.VERSION.SDK_INT < 29 || e !is android.app.RecoverableSecurityException) throw e
                    retryUri = uri
                    e.userAction.actionIntent.intentSender
                }
            }
            pendingDelete = result
            startIntentSenderForResult(sender, deleteRequest, null, 0, 0, 0)
        } catch (e: Exception) {
            pendingDelete = null
            retryUri = null
            result.error("delete", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == writeRequest) {
            val result = pendingWrite
            pendingWrite = null
            result?.success(resultCode == Activity.RESULT_OK)
            return
        }
        if (requestCode != deleteRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingDelete ?: return
        pendingDelete = null
        val retry = retryUri
        retryUri = null
        try {
            if (resultCode == Activity.RESULT_OK && retry != null) {
                check(contentResolver.delete(retry, null, null) == 1)
            }
            result.success(resultCode == Activity.RESULT_OK)
        } catch (e: Exception) {
            result.error("delete", e.message, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(PlaybackEqualizer::class.java)) {
            flutterEngine.plugins.add(PlaybackEqualizer())
        }
        if (!flutterEngine.plugins.has(PlaybackWidgetPlugin::class.java)) {
            flutterEngine.plugins.add(PlaybackWidgetPlugin())
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val app = applicationContext
        TransferService.events = MethodChannel(messenger, "tunomize/transfer").apply {
            setMethodCallHandler { call, result ->
                val service = Intent(app, TransferService::class.java)
                try {
                    when (call.method) {
                        "start" -> {
                            if (Build.VERSION.SDK_INT >= 26) app.startForegroundService(service)
                            else app.startService(service)
                        }
                        "stop" -> app.stopService(service)
                        else -> return@setMethodCallHandler result.notImplemented()
                    }
                    result.success(null)
                } catch (e: Exception) {
                    result.error("transfer", e.message, null)
                }
            }
        }
        // A dedicated channel buffers a cold-start tap until HomePage is ready.
        navigation = MethodChannel(messenger, "tunomize/navigation")
        handlePlayerTap(intent)
        MethodChannel(messenger, "tunomize/write").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestWrite" -> requestWrite(listOf(call.arguments as String), result)
                "requestWrites" -> requestWrite(call.arguments<List<String>>()!!, result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, "tunomize/delete").setMethodCallHandler { call, result ->
            if (call.method == "delete") requestDelete(call.arguments as String, result)
            else result.notImplemented()
        }
        MethodChannel(messenger, "tunomize/media", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            if (call.method == "publishSong" && Build.VERSION.SDK_INT >= 29) {
                try {
                    val source = java.io.File(call.argument<String>("path")!!).canonicalFile
                    require(source.path.startsWith(cacheDir.canonicalPath + "/"))
                    val values = android.content.ContentValues().apply {
                        put(MediaStore.Audio.Media.DISPLAY_NAME, call.argument<String>("name")!!)
                        put(MediaStore.Audio.Media.MIME_TYPE, "audio/mpeg")
                        put(MediaStore.Audio.Media.RELATIVE_PATH, "Music/Tunomize")
                        put(MediaStore.Audio.Media.IS_PENDING, 1)
                    }
                    val uri = checkNotNull(contentResolver.insert(
                        MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values))
                    try {
                        checkNotNull(contentResolver.openOutputStream(uri)).use { output ->
                            source.inputStream().use { it.copyTo(output) }
                        }
                        values.clear()
                        values.put(MediaStore.Audio.Media.IS_PENDING, 0)
                        check(contentResolver.update(uri, values, null, null) == 1)
                        result.success(null)
                    } catch (e: Exception) {
                        contentResolver.delete(uri, null, null)
                        throw e
                    }
                } catch (e: Exception) {
                    result.error("publish", e.message, null)
                }
                return@setMethodCallHandler
            }
            if (call.method != "names") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val paths = call.arguments as List<*>
            val names = mutableMapOf<String, List<String?>>()
            try {
                val columns = arrayOf(MediaStore.Audio.Media.DATA, MediaStore.Audio.Media.TITLE,
                    MediaStore.Audio.Media.ARTIST)
                val placeholders = paths.joinToString(",") { "?" }
                contentResolver.query(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, columns,
                    "${columns[0]} IN ($placeholders)", paths.map { it as String }.toTypedArray(), null
                )?.use { cursor ->
                    while (cursor.moveToNext()) {
                        names[cursor.getString(0)] = listOf(cursor.getString(1), cursor.getString(2))
                    }
                }
                result.success(names)
            } catch (error: RuntimeException) {
                result.error("media_index", error.message, null)
            }
        }
    }
}
