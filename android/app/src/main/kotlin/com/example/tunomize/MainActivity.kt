package com.example.tunomize

import android.Manifest
import android.content.pm.PackageManager
import android.provider.MediaStore
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var pendingDelete: MethodChannel.Result? = null
    private var retryUri: android.net.Uri? = null
    private val deleteRequest = 4187
    private val bluetoothRequest = 4188

    override fun onPostResume() {
        super.onPostResume()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return

        val prefs = getSharedPreferences("playback", MODE_PRIVATE)
        val key = "bluetoothStartupPromptHandled"
        if (prefs.getBoolean(key, false)) return

        // The system dialog resumes this activity again, even after a denial.
        prefs.edit().putBoolean(key, true).apply()
        val permission = Manifest.permission.BLUETOOTH_CONNECT
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED &&
            !shouldShowRequestPermissionRationale(permission)
        ) {
            requestPermissions(arrayOf(permission), bluetoothRequest)
        }
    }

    private fun requestDelete(path: String, result: MethodChannel.Result) {
        if (pendingDelete != null) {
            result.error("busy", "Deletion already pending", null)
            return
        }
        try {
            val audio = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            val id = contentResolver.query(audio, arrayOf(MediaStore.Audio.Media._ID),
                "${MediaStore.Audio.Media.DATA} = ?", arrayOf(path), null)?.use {
                if (it.moveToFirst()) it.getLong(0) else null
            } ?: error("File not found in audio library")
            val uri = ContentUris.withAppendedId(audio, id)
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
        if (!flutterEngine.plugins.has(PlaybackWidgetPlugin::class.java)) {
            flutterEngine.plugins.add(PlaybackWidgetPlugin())
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "tunomize/delete").setMethodCallHandler { call, result ->
            if (call.method == "delete") requestDelete(call.arguments as String, result)
            else result.notImplemented()
        }
        MethodChannel(messenger, "tunomize/media", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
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
