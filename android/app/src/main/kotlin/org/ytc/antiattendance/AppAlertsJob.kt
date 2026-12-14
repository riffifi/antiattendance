package org.ytc.antiattendance

import android.app.job.JobParameters
import android.app.job.JobService
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class AppAlertsJob : JobService() {
    private var engine: FlutterEngine? = null
    private val handler = Handler(Looper.getMainLooper())
    private var generation = 0
    override fun onStartJob(params: JobParameters): Boolean {
        val current = ++generation
        val revision = AppAlertsScheduler.revision(this)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val worker = FlutterEngine(applicationContext)
        worker.plugins.add(SessionRotation())
        engine = worker
        val alerts = AppAlertsChannel(this, revision)
        MethodChannel(worker.dartExecutor.binaryMessenger, "antiattendance/app_alerts").setMethodCallHandler { call, result ->
            if (current != generation) { result.success(null); return@setMethodCallHandler }
            if (call.method == "finished") {
                result.success(null)
                val retry = call.argument<Boolean>("success") != true
                handler.post { if (current == generation) { engine?.destroy(); engine = null; jobFinished(params, retry) } }
            } else alerts.onMethodCall(call, result)
        }
        MethodChannel(worker.dartExecutor.binaryMessenger, "antiattendance/study_summary").setMethodCallHandler { call, result ->
            if (current != generation || revision != AppAlertsScheduler.revision(this)) { result.success(null); return@setMethodCallHandler }
            when (call.method) {
                "revision" -> result.success(revision)
                "reset" -> {
                    val remind = call.argument<Boolean>("expired") == true && AppAlertsScheduler.canRemindSignIn(this)
                    StudySummaryScheduler.reset(this)
                    if (remind) AppAlertsScheduler.authNeeded(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        worker.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "appAlertsBackground"))
        handler.postDelayed({ if (current == generation && engine != null) {
            ++generation; engine?.destroy(); engine = null; jobFinished(params, true)
        } }, 120000)
        return true
    }
    override fun onStopJob(params: JobParameters): Boolean { ++generation; engine?.destroy(); engine = null; return true }
    override fun onDestroy() { ++generation; engine?.destroy(); engine = null; handler.removeCallbacksAndMessages(null); super.onDestroy() }
}
