package org.ytc.antiattendance

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** One handler for foreground and background engines; workers cannot configure identity or settings. */
internal class AppAlertsChannel(private val context: Context, private val workerRevision: Long? = null,
    private val takeOpen: (() -> Map<String, String>?)? = null) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (workerRevision != null && workerRevision != AppAlertsScheduler.revision(context)) { result.success(null); return }
        try {
            val scope = call.argument<String>("scope") ?: ""
            when (call.method) {
                "state" -> result.success(AppAlertsScheduler.state(context, scope))
                "configure" -> result.success(workerRevision == null && AppAlertsScheduler.configure(context, scope,
                    (call.argument<Number>("revision") ?: -1L).toLong(), (call.argument<Number>("version") ?: -1L).toLong(), call.argument<Map<*, *>>("options")))
                "commit" -> result.success(AppAlertsScheduler.commit(context, scope,
                    (call.argument<Number>("revision") ?: -1L).toLong(), (call.argument<Number>("version") ?: -1L).toLong(),
                    (call.argument<Number>("generation") ?: -1L).toLong(), call.argument<Map<*, *>>("baseline") ?: emptyMap<String, Any>(),
                    call.argument<List<*>>("events") ?: emptyList<Any>(), call.argument<List<*>>("tasks")))
                "read" -> { AppAlertsScheduler.markRead(context, scope, call.argument<String>("id")); result.success(null) }
                "clear" -> { AppAlertsScheduler.clearHistory(context, scope); result.success(null) }
                "test" -> result.success(workerRevision == null && AppAlertsScheduler.test(context, scope, call.argument<String>("title") ?: "AA", call.argument<String>("body") ?: ""))
                "takeOpen" -> result.success(takeOpen?.invoke())
                "settings" -> {
                    if (context !is Activity) { result.success(false); return }
                    val exact = call.argument<Boolean>("exact") == true
                    val channel = call.argument<String>("channel")
                    val intent = when {
                        exact && Build.VERSION.SDK_INT >= 31 -> Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}"))
                        channel in setOf("requests", "classes", "signin") && Build.VERSION.SDK_INT >= 26 -> Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName).putExtra(Settings.EXTRA_CHANNEL_ID, "aa_$channel")
                        else -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    }
                    context.startActivity(intent); result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) { result.error("alerts_failed", error.message ?: "Could not update notifications", null) }
    }
}
