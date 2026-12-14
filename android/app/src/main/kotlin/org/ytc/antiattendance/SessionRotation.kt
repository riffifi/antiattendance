package org.ytc.antiattendance

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/** UI, widget and alert engines share one rotating credential. All channel
 * callbacks and detach events run on the Android main thread. */
class SessionRotation : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private var waiting: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "antiattendance/session_rotation")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> when {
                    owner === this || waiting != null -> result.error("busy", "Already queued", null)
                    owner == null -> {
                        owner = this
                        result.success(true)
                    }
                    else -> {
                        waiting = result
                        queue.addLast(this)
                    }
                }
                "release" -> {
                    release()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun release() {
        if (owner !== this) return
        val next = queue.pollFirst()
        owner = next
        val pending = next?.waiting
        next?.waiting = null
        pending?.success(true)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        queue.remove(this)
        waiting = null
        release()
    }

    companion object {
        private var owner: SessionRotation? = null
        private val queue = java.util.ArrayDeque<SessionRotation>()
    }
}
