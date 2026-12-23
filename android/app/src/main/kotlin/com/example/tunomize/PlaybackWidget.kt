package com.example.tunomize

import android.media.AudioDeviceInfo
import android.media.MediaRouter
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

// Keep controls connected to the audio engine even while the activity is hidden.
class PlaybackWidgetPlugin : FlutterPlugin {
    private var audio: android.media.AudioManager? = null
    private var router: MediaRouter? = null
    private val bluetoothOutputs = setOf(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
        AudioDeviceInfo.TYPE_BLE_HEADSET, AudioDeviceInfo.TYPE_BLE_SPEAKER,
        AudioDeviceInfo.TYPE_HEARING_AID, AudioDeviceInfo.TYPE_BLE_BROADCAST)

    // Connected devices are not necessarily the selected media output.
    @Suppress("DEPRECATION")
    private fun sample(manager: android.media.AudioManager): Map<String, Any?> {
        val outputs = manager.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS)
            .filter { it.type in bluetoothOutputs }
        val selected = if (android.os.Build.VERSION.SDK_INT >= 33) {
            val attributes = android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC).build()
            manager.getAudioDevicesForAttributes(attributes)
        } else emptyList()
        val active = selected.filter { it.type in bluetoothOutputs }
        val legacy = router?.getSelectedRoute(MediaRouter.ROUTE_TYPE_LIVE_AUDIO)
        val bluetooth = if (selected.isNotEmpty()) active.isNotEmpty()
            else legacy?.deviceType == MediaRouter.RouteInfo.DEVICE_TYPE_BLUETOOTH ||
                (outputs.isNotEmpty() && manager.isBluetoothA2dpOn)
        val device = if (active.isNotEmpty()) active.singleOrNull() else outputs.singleOrNull()
        val address = if (bluetooth && android.os.Build.VERSION.SDK_INT >= 28)
            device?.address?.uppercase()?.takeIf {
                android.bluetooth.BluetoothAdapter.checkBluetoothAddress(it) &&
                    it != "00:00:00:00:00:00" && it != "02:00:00:00:00:00"
            } else null
        val stream = android.media.AudioManager.STREAM_MUSIC
        return mapOf("bluetooth" to bluetooth, "address" to address,
            "id" to if (bluetooth) device?.id else null,
            "level" to manager.getStreamVolume(stream), "max" to manager.getStreamMaxVolume(stream))
    }

    private val routes = object : MediaRouter.SimpleCallback() {
        override fun onRouteSelected(router: MediaRouter, type: Int, route: MediaRouter.RouteInfo) {
            PlaybackWidget.channel?.invokeMethod("bluetoothRoute", null)
        }
    }

 private var callback: android.media.AudioDeviceCallback? = null

 override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        val playback = context.getSharedPreferences("playback", Context.MODE_PRIVATE)
 val manager = context.getSystemService(Context.AUDIO_SERVICE) as android.media.AudioManager
 audio = manager
 router = (context.getSystemService(Context.MEDIA_ROUTER_SERVICE) as MediaRouter).also {
     it.addCallback(MediaRouter.ROUTE_TYPE_LIVE_AUDIO, routes)
 }
 val wired = setOf(android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET,
     android.media.AudioDeviceInfo.TYPE_WIRED_HEADPHONES, android.media.AudioDeviceInfo.TYPE_USB_HEADSET)
 // The first callback also includes devices that were already connected.
 val known = manager.getDevices(android.media.AudioManager.GET_DEVICES_OUTPUTS).map { it.id }.toMutableSet()
 callback = object : android.media.AudioDeviceCallback() {
     override fun onAudioDevicesRemoved(devices: Array<out android.media.AudioDeviceInfo>) {
         devices.forEach { known.remove(it.id) }
         if (devices.any { it.type in bluetoothOutputs }) {
             PlaybackWidget.channel?.invokeMethod("bluetoothRoute", null)
         }
     }
     override fun onAudioDevicesAdded(devices: Array<out android.media.AudioDeviceInfo>) {
         val added = devices.filter { it.isSink && known.add(it.id) }
         if (added.any { it.type in bluetoothOutputs }) {
             PlaybackWidget.channel?.invokeMethod("bluetoothRoute", null)
         }
         if (added.any { it.type in wired } && playback.getBoolean("wired", false)) {
             PlaybackWidget.channel?.invokeMethod("autoplay", null)
         }
     }
 }
 manager.registerAudioDeviceCallback(callback, Handler(Looper.getMainLooper()))
 PlaybackWidget.channel = MethodChannel(binding.binaryMessenger, "tunomize/widget").apply {
            setMethodCallHandler { call, result ->
                val prefs = context.getSharedPreferences("playback", Context.MODE_PRIVATE)
                if (call.method == "mediaOutput") {
                    try {
                        result.success(sample(manager))
                    } catch (error: RuntimeException) {
                        result.error("route", "Unable to read media output", null)
                    }
                } else if (call.method == "volumeWarning") {
                    android.widget.Toast.makeText(context, call.arguments as String,
                        android.widget.Toast.LENGTH_LONG).show()
                    result.success(null)
                } else if (call.method == "output") {
                    try {
                        val opened = android.os.Build.VERSION.SDK_INT >= 34 &&
                            android.media.MediaRouter2.getInstance(context).showSystemOutputSwitcher()
                        if (!opened) {
                            context.startActivity(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        }
                        result.success(null)
                    } catch (error: RuntimeException) {
                        result.error("output", "Unable to open audio settings", null)
                    }
                } else if (call.method == "wired") {
                    prefs.edit().putBoolean("wired", call.arguments == true).apply()
                    result.success(null)
                } else if (call.method == "devices") {
                    try {
                        val adapter = (context.getSystemService(Context.BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager).adapter
                        val paired = adapter?.bondedDevices.orEmpty().associate { it.address to (it.name ?: it.address) }
                        val legacy = prefs.getStringSet("allowed", null).orEmpty()
                        if (legacy.isNotEmpty() && paired.isNotEmpty()) {
                            prefs.edit().putStringSet("blocked", paired.keys - legacy).remove("allowed").apply()
                        }
                        result.success(paired)
                    } catch (_: SecurityException) {
                        result.error("permission", "Allow nearby devices to list headphones.", null)
                    }
                } else if (call.method == "blocked") {
                    if (call.arguments is List<*>) {
                        prefs.edit().remove("allowed").putStringSet("blocked", (call.arguments as List<*>).filterIsInstance<String>().toSet()).apply()
                    }
                    result.success(prefs.getStringSet("blocked", null).orEmpty().toList())
                } else if (call.method == "needsPermission") {
                    result.success(android.os.Build.VERSION.SDK_INT >= 31)
                } else if (call.method == "bluetooth") {
                    prefs.edit().putBoolean("enabled", call.arguments == true).apply()
                    result.success(null)
                } else if (call.method == "bluetoothEnabled") {
                    result.success(prefs.getBoolean("enabled", false))
                } else if (call.method == "update") {
                    PlaybackWidget.update(context, call.arguments as Map<*, *>)
                    result.success(null)
                } else result.notImplemented()
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        router?.removeCallback(routes)
        audio?.unregisterAudioDeviceCallback(callback)
        PlaybackWidget.channel?.setMethodCallHandler(null)
        PlaybackWidget.channel = null
        PlaybackWidget.update(binding.applicationContext, emptyMap<String, Any>())
    }
}

class CompactPlaybackWidget : PlaybackWidget()

open class PlaybackWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            "previous", "toggle", "next", "shuffle", "repeat", "exit" -> {
                val engine = channel
                if (engine == null || state["title"] == null) render(context)
                else engine.invokeMethod(intent.action!!, null)
            }
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        var channel: MethodChannel? = null
        private var state: Map<*, *> = emptyMap<String, Any>()
        private val decoder = Executors.newSingleThreadExecutor()
        private var artPath: String? = null
        private var art: Bitmap? = null

        fun update(context: Context, data: Map<*, *>) {
            state = data
            render(context)
        }

        private fun render(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PlaybackWidget::class.java))
            val small = manager.getAppWidgetIds(ComponentName(context, CompactPlaybackWidget::class.java))
            if (ids.isEmpty() && small.isEmpty()) return
            val path = state["art"] as? String
            if (artPath != path) {
                artPath = path
                art = null
                if (path != null) decoder.execute {
                    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeFile(path, options)
                    if (options.outWidth <= 0 || options.outHeight <= 0) return@execute
                    options.inJustDecodeBounds = false
                    // BitmapFactory can leave inSampleSize at zero after a bounds-only decode.
                    val longestSide = maxOf(options.outWidth, options.outHeight)
                    var sampleSize = 1
                    while (longestSide / sampleSize > 480) sampleSize *= 2
                    options.inSampleSize = sampleSize
                    val bitmap = BitmapFactory.decodeFile(path, options)
                    Handler(Looper.getMainLooper()).post {
                        if (artPath == path) {
                            art = bitmap
                            render(context)
                        }
                    }
                }
            }

            if (ids.isNotEmpty()) manager.updateAppWidget(ids, buildViews(context, false))
            if (small.isNotEmpty()) manager.updateAppWidget(small, buildViews(context, true))
        }

        private fun buildViews(context: Context, compact: Boolean): RemoteViews {
            val views = RemoteViews(context.packageName,
                if (compact) R.layout.compact_widget else R.layout.playback_widget)
            val title = state["title"] as? String
            val playing = state["playing"] == true
            val visibility = if (title == null) View.GONE else View.VISIBLE
            views.setViewVisibility(R.id.widget_controls, visibility)
            if (compact) {
                views.setViewVisibility(R.id.widget_title, if (title == null) View.VISIBLE else View.GONE)
                views.setContentDescription(R.id.widget_root, title ?: context.getString(R.string.widget_open))
            } else {
                views.setViewVisibility(R.id.widget_exit, visibility)
                views.setTextViewText(R.id.widget_artist, state["artist"] as? String)
            }
            views.setTextViewText(R.id.widget_title, title ?: context.getString(R.string.widget_open))
            views.setImageViewBitmap(R.id.widget_art, art)
            views.setImageViewResource(R.id.widget_play,
                if (playing) R.drawable.widget_pause else R.drawable.widget_play)
            views.setContentDescription(R.id.widget_play, context.getString(
                if (playing) R.string.widget_pause else R.string.widget_play))
            val open = Intent(context, MainActivity::class.java)
                .setAction(MainActivity.OPEN_PLAYER)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(R.id.widget_root,
                PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_IMMUTABLE))
            fun bind(id: Int, action: String) {
                val intent = Intent(context, PlaybackWidget::class.java).setAction(action)
                views.setOnClickPendingIntent(id,
                    PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE))
            }
            fun mode(id: Int, action: String, label: Int) {
                bind(id, action)
                val enabled = state[action] == true
                views.setInt(id, "setColorFilter", if (enabled) 0xFFFFCD66.toInt() else 0xFFFFFFFF.toInt())
                views.setContentDescription(id, context.getString(label) + if (enabled) ", on" else ", off")
            }
            if (!compact) {
                mode(R.id.widget_shuffle, "shuffle", R.string.widget_shuffle)
                mode(R.id.widget_repeat, "repeat", R.string.widget_repeat)
                bind(R.id.widget_exit, "exit")
            }
            bind(R.id.widget_previous, "previous")
            bind(R.id.widget_play, "toggle")
            bind(R.id.widget_next, "next")
            return views
        }
    }
}
