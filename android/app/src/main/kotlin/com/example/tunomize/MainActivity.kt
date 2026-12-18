package com.example.tunomize

import android.provider.MediaStore
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(PlaybackWidgetPlugin::class.java)) {
            flutterEngine.plugins.add(PlaybackWidgetPlugin())
        }
        val messenger = flutterEngine.dartExecutor.binaryMessenger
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
