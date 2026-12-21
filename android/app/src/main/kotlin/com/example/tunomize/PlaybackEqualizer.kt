package com.example.tunomize

import android.media.audiofx.Equalizer
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.ln

class PlaybackEqualizer : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private val effects = mutableMapOf<Int, Equalizer>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "tunomize/eq")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "apply") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val sessions = call.argument<List<Int>>("sessions")!!.filter { it > 0 }
            val gains = call.argument<List<Int>>("gains")!!
            val frequencies = call.argument<List<Int>>("frequencies")!!
            try {
                for (id in effects.keys.toList()) {
                    if (id !in sessions || gains.all { it == 0 }) effects.remove(id)?.release()
                }
                if (gains.any { it != 0 }) for (id in sessions) {
                    val eq = effects.getOrPut(id) { Equalizer(0, id) }
                    val range = eq.bandLevelRange
                    for (i in 0 until eq.numberOfBands.toInt()) {
                        val hz = eq.getCenterFreq(i.toShort()) / 1000.0
                        val index = frequencies.indices.minBy { abs(ln(hz / frequencies[it])) }
                        val level = (100 * gains[index]).coerceIn(range[0].toInt(), range[1].toInt())
                        eq.setBandLevel(i.toShort(), level.toShort())
                    }
                    check(eq.setEnabled(true) == 0)
                }
                result.success(null)
            } catch (e: RuntimeException) {
                clear()
                result.error("unavailable", e.message, null)
            }
        }
    }

    private fun clear() {
        effects.values.forEach { it.release() }
        effects.clear()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        clear()
    }
}
