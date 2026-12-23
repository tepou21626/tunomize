package com.example.tunomize

import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import com.ryanheise.audioservice.AudioServicePlugin

class BluetoothReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != BluetoothDevice.ACTION_ACL_CONNECTED) return
        val prefs = context.getSharedPreferences("playback", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("enabled", false)) return
        @Suppress("DEPRECATION")
        val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE) ?: return
        val address = try { device.address } catch (_: SecurityException) { return }
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val pending = goAsync()
        val handler = Handler(Looper.getMainLooper())
        // ACL connects before the audio profile becomes available.
        fun checkRoute(attempt: Int) {
            if (!prefs.getBoolean("enabled", false) ||
                address in prefs.getStringSet("blocked", null).orEmpty() ||
                prefs.getStringSet("allowed", null)?.let { it.isNotEmpty() && address !in it } == true) {
                pending.finish()
                return
            }
            val connected = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any {
                (it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                    it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_BLE_SPEAKER) &&
                    (android.os.Build.VERSION.SDK_INT < 28 || it.address == address)
            }
            if (!connected && attempt < 12) {
                handler.postDelayed({ checkRoute(attempt + 1) }, 400)
                return
            }
            var done = false
            fun finish() {
                if (!done) pending.finish()
                done = true
            }
            try {
                if (connected) {
                    val engine = AudioServicePlugin.getFlutterEngine(context.applicationContext)
                    if (!engine.plugins.has(PlaybackWidgetPlugin::class.java)) {
                        engine.plugins.add(PlaybackWidgetPlugin())
                    }
                    // Keep the process alive while Dart restores the queue on a cold start.
                    handler.postDelayed({ finish() }, 3500)
                    PlaybackWidget.channel?.invokeMethod("bluetoothAutoplay", address, object : MethodChannel.Result {
                        override fun success(result: Any?) = finish()
                        override fun error(code: String, message: String?, details: Any?) = finish()
                        override fun notImplemented() = finish()
                    })
                } else finish()
            } catch (error: RuntimeException) {
                android.util.Log.w("Tunomize", "Unable to start Bluetooth playback", error)
                finish()
            }
        }
        checkRoute(0)
    }
}
