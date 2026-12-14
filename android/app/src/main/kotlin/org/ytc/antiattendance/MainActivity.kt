package org.ytc.antiattendance

import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Build
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.cardemulation.CardEmulation
import android.nfc.tech.IsoDep
import android.nfc.tech.NfcA
import android.os.SystemClock
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import androidx.webkit.CookieManagerCompat
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewFeature

class MainActivity : FlutterActivity() {
    private class ObserveStartException(val code: String, message: String) : IllegalStateException(message)

    companion object {
        const val ACTION_SCAN_ALL = "org.ytc.antiattendance.SCAN_ALL"
        const val ACTION_NFC_PASSES = "org.ytc.antiattendance.NFC_PASSES"
    }

    private var updatesChannel: MethodChannel? = null
    private var pendingUpdateOpen = false
    private var pendingUpdateTag: String? = null
    private var widgetChannel: MethodChannel? = null
    private val summaryPermissionResults = mutableListOf<MethodChannel.Result>()
    private var alertsChannel: MethodChannel? = null
    private var pendingAlertOpen: Map<String, String>? = null
    private var summaryChannel: MethodChannel? = null
    private var pendingSummaryOpen = false
    private var pendingInstallPath: String? = null
    private var pendingWidgetScan = false
    private var pendingNfcPassRequest = false
    private var nfcChannel: MethodChannel? = null
    private var readerRequested = false
    private var readerActive = false
    private var turnstileChannel: MethodChannel? = null
    private var turnstileRequested = false
    private var turnstileActive = false
    private var fieldCallback: CardEmulation.NfcEventCallback? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingAlertOpen = intent?.takeIf { it.action == AppAlertsScheduler.ACTION_OPEN }?.let { AppAlertsScheduler.openRequest(this, it) }
        pendingSummaryOpen = intent?.action == StudySummaryScheduler.ACTION_OPEN
        pendingUpdateOpen = intent?.action == UpdateNotifier.ACTION_OPEN
        pendingWidgetScan = intent?.action == ACTION_SCAN_ALL
        pendingNfcPassRequest = intent?.action == ACTION_NFC_PASSES
        pendingInstallPath = savedInstanceState?.getString("pendingInstallPath")
        super.onCreate(savedInstanceState)
        stopPassQueue()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(SessionRotation())
        flutterEngine.plugins.add(CoursePdf())
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/debug")
            .setMethodCallHandler { call, result ->
                if (call.method != "snapshot") {
                    result.notImplemented()
                } else {
                    try {
                        result.success(DebugDiagnostics.snapshot(this) + mapOf(
                            "nfc_reader_requested" to readerRequested,
                            "nfc_reader_active" to readerActive,
                            "turnstile_probe_active" to turnstileActive,
                        ))
                    } catch (_: Exception) {
                        result.error("DIAGNOSTICS_UNAVAILABLE", "Could not read device diagnostics", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/batch_login")
            .setMethodCallHandler { call, result ->
                if (call.method == "supported") {
                    result.success(WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE))
                    return@setMethodCallHandler
                }
                val name = call.argument<String>("profile")
                if (name == null || !name.matches(Regex("aa_batch_[0-9]+_[0-9]+")) ||
                    !WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)) {
                    result.error("unsupported", "Batch login profile unavailable", null)
                    return@setMethodCallHandler
                }
                try {
                    when (call.method) {
                        "cookies" -> {
                            val manager = ProfileStore.getInstance().getProfile(name)?.cookieManager
                            result.success(manager?.getCookie("https://pulse.mirea.ru/rtu_tc.rtu_attend.app.UserService/GetMeInfo"))
                        }
                        "cookieInfo" -> {
                            val manager = ProfileStore.getInstance().getProfile(name)?.cookieManager
                            result.success(if (manager != null && WebViewFeature.isFeatureSupported(WebViewFeature.GET_COOKIE_INFO))
                                CookieManagerCompat.getCookieInfo(manager, "https://pulse.mirea.ru/rtu_tc.rtu_attend.app.UserService/GetMeInfo")
                                else emptyList<String>())
                        }
                        "clear" -> {
                            val manager = ProfileStore.getInstance().getProfile(name)?.cookieManager
                            if (manager == null) result.success(null)
                            else manager.removeAllCookies { result.success(null) }
                        }
                        "dispose" -> result.success(ProfileStore.getInstance().deleteProfile(name))
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("profile_busy", "Login browser profile is still in use", null)
                }
            }
        alertsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/app_alerts").also { channel ->
            channel.setMethodCallHandler(AppAlertsChannel(this, takeOpen = {
                pendingAlertOpen?.also { pendingAlertOpen = null; intent?.action = Intent.ACTION_MAIN }
            }))
        }
        summaryChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/study_summary")
        summaryChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "revision" -> result.success(StudySummaryScheduler.prefs(this).getLong("revision", 0L))
                "reset" -> {
                    val remind = call.argument<Boolean>("expired") == true && AppAlertsScheduler.canRemindSignIn(this)
                    StudySummaryScheduler.reset(this)
                    if (remind) AppAlertsScheduler.authNeeded(this)
                    result.success(null)
                }
                "enable" -> {
                    StudySummaryScheduler.configure(this, call.argument<Boolean>("enabled") == true, null)
                    result.success(null)
                }
                "configure" -> {
                    val revision = (call.argument<Number>("revision") ?: 0L).toLong()
                    if (revision != StudySummaryScheduler.prefs(this).getLong("revision", 0L)) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    if (call.argument<Boolean>("enabled") == true && !StudySummaryScheduler.prefs(this).getBoolean("enabled", false)) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    StudySummaryScheduler.configure(this, call.argument<Boolean>("enabled") == true, call.argument<List<*>>("tasks"))
                    result.success(null)
                }
                "requestPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        summaryPermissionResults.add(result)
                        if (summaryPermissionResults.size == 1) requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 7403)
                    } else result.success(androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled())
                }
                "last" -> result.success(StudySummaryScheduler.prefs(this).getString("last", null))
                "takeOpenRequest" -> { result.success(pendingSummaryOpen); pendingSummaryOpen = false }
                else -> result.notImplemented()
            }
        }
        updatesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/updates")
        updatesChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "configure" -> {
                    UpdateNotifier.configure(this, call.argument<String>("language"))
                    result.success(null)
                }
                "takeOpenRequest" -> {
                    result.success(pendingUpdateOpen)
                    pendingUpdateOpen = false
                }
                "notify" -> {
                    val tag = call.argument<String>("tag")
                    if (tag != null && UpdateNotifier.isNewer(this, tag)) {
                        val prefs = UpdateNotifier.preferences(this)
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                            !prefs.getBoolean("permission_requested", false)) {
                            prefs.edit().putBoolean("permission_requested", true).apply()
                            pendingUpdateTag = tag
                            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 7303)
                        } else UpdateNotifier.show(this, tag)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/nfc_pass").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "quickSave" -> {
                        QuickPass.save(this, call.argument<String>("number")!!.toLong(), call.argument<Number>("until")!!.toLong())
                        result.success(null)
                    }
                    "quickClear" -> {
                        QuickPass.clear(this)
                        result.success(null)
                    }
                    "quickOverlay" -> {
                        if (!android.provider.Settings.canDrawOverlays(this)) {
                            startActivity(Intent(android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION, android.net.Uri.parse("package:$packageName")))
                        }
                        result.success(null)
                    }
                    "quickReady" -> result.success(QuickPass.read(this) != null)
                    "openNfcSettings" -> {
                        startActivity(Intent(android.provider.Settings.ACTION_NFC_SETTINGS))
                        result.success(null)
                    }
                    "pinNfcWidget" -> {
                        val manager = android.appwidget.AppWidgetManager.getInstance(this)
                        if (Build.VERSION.SDK_INT < 26 || !manager.isRequestPinAppWidgetSupported) {
                            result.success(false)
                        } else {
                            val provider = if (call.argument<Boolean>("compact") == true)
                                NfcPassCompactWidgetProvider::class.java else NfcPassWidgetProvider::class.java
                            result.success(manager.requestPinAppWidget(ComponentName(this, provider), Bundle().apply {
                                putParcelable(android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_PREVIEW,
                                    android.widget.RemoteViews(packageName,
                                        if (call.argument<Boolean>("compact") == true) R.layout.nfc_pass_widget_compact else R.layout.nfc_pass_widget))
                            }, null))
                        }
                    }
                    "start" -> {
                        val adapter = NfcAdapter.getDefaultAdapter(this)
                        if (adapter == null) {
                            result.error("NFC_UNAVAILABLE", "NFC is unavailable", null)
                            return@setMethodCallHandler
                        }
                        if (!adapter.isEnabled) {
                            result.error("NFC_DISABLED", "NFC is disabled", null)
                            return@setMethodCallHandler
                        }
                        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)) {
                            result.error("NFC_HCE_UNAVAILABLE", "NFC card emulation is unavailable", null)
                            return@setMethodCallHandler
                        }
                        check(!readerRequested && !turnstileRequested) { "Close NFC diagnostics first." }
                        val raw = call.argument<List<Map<String, Any>>>("passes") ?: error("Missing passes")
                        val values = raw.map {
                            PassQueue.Pass(
                                it["accountId"] as String,
                                (it["number"] as String).toLong(),
                                (it["expiresAt"] as Number).toLong(),
                            )
                        }
                        val emulation = CardEmulation.getInstance(adapter)
                        val service = ComponentName(this, DigitalPassService::class.java)
                        try {
                            check(emulation.registerAidsForService(service, CardEmulation.CATEGORY_OTHER, listOf("F222222222"))) {
                                "Android could not register the campus NFC application."
                            }
                            check(emulation.setPreferredService(this, service)) {
                                "Android could not select this app for NFC."
                            }
                            PassQueue.start(values, call.argument<Int>("intervalSeconds") ?: 60, call.argument<Boolean>("single") == true)
                            window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } catch (error: Exception) {
                            stopPassQueue()
                            throw error
                        }
                        result.success(PassQueue.status())
                    }
                    "renew" -> {
                        val raw = call.argument<List<Map<String, Any>>>("passes") ?: error("Missing passes")
                        PassQueue.renew(raw.map {
                            PassQueue.Pass(it["accountId"] as String,
                                (it["number"] as String).toLong(),
                                (it["expiresAt"] as Number).toLong())
                        })
                        result.success(null)
                    }
                    "status" -> result.success(PassQueue.status())
                    "stop" -> {
                        stopPassQueue()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("NFC_PASS_ERROR", error.message, null)
            }
        }
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/launcher_widget")
        widgetChannel?.setMethodCallHandler { call, result ->
            if (call.method == "pinScanWidget") {
                val manager = android.appwidget.AppWidgetManager.getInstance(this)
                if (Build.VERSION.SDK_INT < 26 || !manager.isRequestPinAppWidgetSupported) result.success(false)
                else {
                    val compact = call.argument<Boolean>("compact") == true
                    val provider = if (compact) ScanAllCompactWidgetProvider::class.java else ScanAllWidgetProvider::class.java
                    val preview = Bundle().apply { putParcelable(android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_PREVIEW,
                        android.widget.RemoteViews(packageName, if (compact) R.layout.scan_all_widget_compact else R.layout.scan_all_widget)) }
                    result.success(manager.requestPinAppWidget(ComponentName(this, provider), preview, null))
                }
                return@setMethodCallHandler
            }
            if (call.method == "setWidgetLanguage") {
                val language = call.argument<String>("language")
                getSharedPreferences("launcher_widgets", MODE_PRIVATE).edit().apply {
                    if (language == null) remove("language") else putString("language", language)
                }.apply()
                val manager = android.appwidget.AppWidgetManager.getInstance(this)
                val providers = listOf(
                    ScanAllWidgetProvider(), ScanAllCompactWidgetProvider(), NfcPassWidgetProvider(), NfcPassCompactWidgetProvider(),
                )
                for (provider in providers) {
                    val ids = manager.getAppWidgetIds(ComponentName(this, provider.javaClass))
                    if (ids.isNotEmpty()) provider.onUpdate(this, manager, ids)
                }
                result.success(null)
            } else if (call.method == "takeNfcPassRequest") {
                val requested = pendingNfcPassRequest || intent?.action == ACTION_NFC_PASSES
                pendingNfcPassRequest = false
                if (requested) intent?.action = Intent.ACTION_MAIN
                result.success(requested)
            } else if (call.method == "takeScanAllRequest") {
                val requested = pendingWidgetScan || intent?.action == ACTION_SCAN_ALL
                pendingWidgetScan = false
                if (requested) intent?.action = Intent.ACTION_MAIN
                result.success(requested)
            } else {
                result.notImplemented()
            }
        }
        nfcChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/nfc_diagnostics")
        nfcChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val adapter = NfcAdapter.getDefaultAdapter(this)
                    when {
                        adapter == null -> result.error("NFC_UNAVAILABLE", "This device has no NFC reader", null)
                        !adapter.isEnabled -> result.error("NFC_DISABLED", "NFC is turned off", null)
                        else -> {
                            readerRequested = true
                            try {
                                enableDiagnosticsReader(adapter)
                                result.success(null)
                            } catch (error: Exception) {
                                readerRequested = false
                                result.error("NFC_ERROR", error.message, null)
                            }
                        }
                    }
                }
                "stop" -> {
                    readerRequested = false
                    disableDiagnosticsReader()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        turnstileChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/turnstile_probe")
        turnstileChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val adapter = NfcAdapter.getDefaultAdapter(this)
                    when {
                        adapter == null -> result.error("NFC_UNAVAILABLE", "This device has no NFC", null)
                        !adapter.isEnabled -> result.error("NFC_DISABLED", "NFC is turned off", null)
                        Build.VERSION.SDK_INT < 35 -> result.error("OBSERVE_UNAVAILABLE", "Requires Android 15 or newer", null)
                        !packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION) ->
                            result.error("OBSERVE_UNAVAILABLE", "This device has no NFC host card emulation", null)
                        else -> {
                            turnstileRequested = true
                            try {
                                result.success(startTurnstileProbeOrFallback(adapter))
                            } catch (error: Exception) {
                                turnstileRequested = false
                                stopTurnstileProbe()
                                result.error(
                                    (error as? ObserveStartException)?.code ?: "OBSERVE_ERROR",
                                    error.message,
                                    null,
                                )
                            }
                        }
                    }
                }
                "stop" -> {
                    turnstileRequested = false
                    stopTurnstileProbe()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "antiattendance/installer")
            .setMethodCallHandler { call, result ->
                if (call.method != "installApk") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val path = call.argument<String>("path")
                        ?: throw IllegalArgumentException("Missing APK path")
                    val allowedDirectory = File(cacheDir, "updates").canonicalFile
                    val apk = File(path).canonicalFile
                    if (apk.parentFile != allowedDirectory || !apk.isFile ||
                        apk.name != "antiattendance-update.apk") {
                        throw IllegalArgumentException("Invalid update file")
                    }
                    if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                        pendingInstallPath = apk.path
                        startActivity(Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            android.net.Uri.parse("package:$packageName")))
                        result.error("INSTALL_PERMISSION_REQUIRED", "Allow installation from this app", null)
                        return@setMethodCallHandler
                    }
                    launchUpdateInstaller(apk)
                    result.success(null)
                } catch (error: Exception) {
                    result.error("INSTALLER_UNAVAILABLE", error.message, null)
                }
            }

    }

    private fun launchUpdateInstaller(apk: File) {
        val archive = packageManager.getPackageArchiveInfo(apk.path, 0)
            ?: throw IllegalArgumentException("Invalid APK")
        require(archive.packageName == packageName) { "This APK belongs to another app" }
        val uri = FileProvider.getUriForFile(this, "$packageName.update_provider", apk)
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            clipData = ClipData.newRawUri("update", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putString("pendingInstallPath", pendingInstallPath)
        super.onSaveInstanceState(outState)
    }

    override fun onNewIntent(newIntent: Intent) {
        super.onNewIntent(newIntent)
        setIntent(newIntent)
        if (newIntent.action == AppAlertsScheduler.ACTION_OPEN) {
            val request = AppAlertsScheduler.openRequest(this, newIntent) ?: return
            pendingAlertOpen = request
            stopPassQueue()
            alertsChannel?.invokeMethod("open", request, object : MethodChannel.Result {
                override fun success(result: Any?) { if (pendingAlertOpen === request) pendingAlertOpen = null; newIntent.action = Intent.ACTION_MAIN }
                override fun error(code: String, message: String?, details: Any?) = Unit
                override fun notImplemented() = Unit
            })
            return
        }
        if (newIntent.action == StudySummaryScheduler.ACTION_OPEN) {
            pendingSummaryOpen = true
            stopPassQueue()
            summaryChannel?.invokeMethod("openSummary", null, object : MethodChannel.Result {
                override fun success(result: Any?) { pendingSummaryOpen = false; newIntent.action = Intent.ACTION_MAIN }
                override fun error(code: String, message: String?, details: Any?) = Unit
                override fun notImplemented() = Unit
            })
            return
        }
        if (newIntent.action == UpdateNotifier.ACTION_OPEN) {
            pendingUpdateOpen = true
            stopPassQueue()
            updatesChannel?.invokeMethod("openUpdates", null, object : MethodChannel.Result {
                override fun success(result: Any?) { pendingUpdateOpen = false; newIntent.action = Intent.ACTION_MAIN }
                override fun error(code: String, message: String?, details: Any?) = Unit
                override fun notImplemented() = Unit
            })
            return
        }
        val nfcRequest = newIntent.action == ACTION_NFC_PASSES
        if (!nfcRequest && newIntent.action != ACTION_SCAN_ALL) return
        pendingWidgetScan = !nfcRequest
        pendingNfcPassRequest = nfcRequest
        widgetChannel?.invokeMethod(if (nfcRequest) "nfcPasses" else "scanAll", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                pendingWidgetScan = false
                pendingNfcPassRequest = false
                newIntent.action = Intent.ACTION_MAIN
            }

            override fun error(code: String, message: String?, details: Any?) = Unit
            override fun notImplemented() = Unit
        })
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7403) {
            val pending = summaryPermissionResults.toList()
            summaryPermissionResults.clear()
            pending.forEach { it.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) }
        }
        if (requestCode == 7303) {
            val tag = pendingUpdateTag
            pendingUpdateTag = null
            if (tag != null && grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) UpdateNotifier.show(this, tag)
        }
    }

    private fun enableDiagnosticsReader(adapter: NfcAdapter) {
        if (readerActive) return
        val flags = NfcAdapter.FLAG_READER_NFC_A or
            NfcAdapter.FLAG_READER_NFC_B or
            NfcAdapter.FLAG_READER_NFC_F or
            NfcAdapter.FLAG_READER_NFC_V or
            NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK
        adapter.enableReaderMode(this, { tag -> reportTag(tag) }, flags, null)
        readerActive = true
    }

    private fun disableDiagnosticsReader() {
        if (!readerActive) return
        NfcAdapter.getDefaultAdapter(this)?.disableReaderMode(this)
        readerActive = false
    }

    private fun startTurnstileProbe(adapter: NfcAdapter) {
        if (turnstileActive || Build.VERSION.SDK_INT < 35) return
        val emulation = CardEmulation.getInstance(adapter)
        val service = ComponentName(this, TurnstileProbeService::class.java)
        if (!emulation.setPreferredService(this, service)) {
            throw ObserveStartException(
                "OBSERVE_PREFERENCE_FAILED",
                "Android could not select the NFC diagnostic service",
            )
        }
        val enabled = try {
            adapter.setObserveModeEnabled(true)
        } catch (error: Exception) {
            emulation.unsetPreferredService(this)
            throw ObserveStartException(
                if (adapter.isObserveModeSupported) "OBSERVE_ERROR" else "OBSERVE_DISABLED_BY_SYSTEM",
                error.message ?: "Android rejected NFC Observe Mode",
            )
        }
        if (!enabled) {
            emulation.unsetPreferredService(this)
            throw ObserveStartException(
                if (adapter.isObserveModeSupported) "OBSERVE_ERROR" else "OBSERVE_DISABLED_BY_SYSTEM",
                "Android rejected NFC Observe Mode",
            )
        }
        TurnstileProbeBridge.onFrames = { frames ->
            runOnUiThread {
                if (turnstileActive) turnstileChannel?.invokeMethod("frames", frames)
            }
        }
        turnstileActive = true
    }

    private fun startTurnstileProbeOrFallback(adapter: NfcAdapter): String {
        if (fieldCallback != null) return "field"
        if (turnstileActive) return "observe"
        try {
            startTurnstileProbe(adapter)
            return "observe"
        } catch (error: ObserveStartException) {
            if (error.code != "OBSERVE_DISABLED_BY_SYSTEM" || Build.VERSION.SDK_INT < 36) {
                throw error
            }
            // Field callbacks can work when the NFC stack rejects polling-frame Observe Mode.
            startFieldProbe(adapter)
            return "field"
        }
    }

    private fun startFieldProbe(adapter: NfcAdapter) {
        val emulation = CardEmulation.getInstance(adapter)
        val callback = object : CardEmulation.NfcEventCallback {
            override fun onRemoteFieldChanged(isDetected: Boolean) {
                if (fieldCallback !== this || !turnstileRequested) return
                turnstileChannel?.invokeMethod(
                    "fieldChanged",
                    mapOf(
                        "detected" to isDetected,
                        "timestampUs" to SystemClock.elapsedRealtimeNanos() / 1000,
                    ),
                )
            }
        }
        emulation.registerNfcEventCallback(mainExecutor, callback)
        fieldCallback = callback
    }

    private fun stopTurnstileProbe() {
        TurnstileProbeBridge.onFrames = null
        fieldCallback?.let { callback ->
            NfcAdapter.getDefaultAdapter(this)?.let { adapter ->
                runCatching { CardEmulation.getInstance(adapter).unregisterNfcEventCallback(callback) }
            }
            fieldCallback = null
        }
        if (!turnstileActive || Build.VERSION.SDK_INT < 35) return
        val adapter = NfcAdapter.getDefaultAdapter(this)
        if (adapter != null && adapter.isEnabled) {
            adapter.setObserveModeEnabled(false)
            CardEmulation.getInstance(adapter).unsetPreferredService(this)
        }
        turnstileActive = false
    }

    private fun reportTag(tag: Tag) {
        // Only cached protocol metadata is exposed. No identifier, APDU, or pass data is read.
        val data = mutableMapOf<String, Any>(
            "technologies" to tag.techList.map { it.substringAfterLast('.') },
        )
        NfcA.get(tag)?.let { nfcA ->
            data["atqa"] = nfcA.atqa.joinToString("") { "%02X".format(it.toInt() and 0xFF) }
            data["sak"] = "%02X".format(nfcA.sak)
        }
        IsoDep.get(tag)?.let { isoDep ->
            data["historicalBytesLength"] = isoDep.historicalBytes?.size ?: 0
            data["hiLayerResponseLength"] = isoDep.hiLayerResponse?.size ?: 0
            data["maxTransceiveLength"] = isoDep.maxTransceiveLength
            data["extendedApduSupported"] = isoDep.isExtendedLengthApduSupported
        }
        runOnUiThread {
            if (readerRequested) nfcChannel?.invokeMethod("tagDetected", data)
        }
    }

    override fun onPause() {
        stopPassQueue()
        disableDiagnosticsReader()
        stopTurnstileProbe()
        super.onPause()
    }

    private fun stopPassQueue() {
        PassQueue.stop()
        window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        NfcAdapter.getDefaultAdapter(this)?.let {
            if (packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)) {
                try { CardEmulation.getInstance(it).unsetPreferredService(this) } catch (_: Exception) { }
                try {
                    QuickPass.restoreRoute(this)
                } catch (_: Exception) { }
            }
        }
    }

    override fun onDestroy() {
        val pending = summaryPermissionResults.toList()
        summaryPermissionResults.clear()
        pending.forEach { it.error("activity_closed", "Notification permission request was interrupted", null) }
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        AppAlertsScheduler.reschedule(this)
        AppAlertsScheduler.scheduleJob(this)
        pendingInstallPath?.let { path ->
            if (Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()) {
                pendingInstallPath = null
                runCatching {
                    val apk = File(path).canonicalFile
                    require(apk.parentFile == File(cacheDir, "updates").canonicalFile && apk.name == "antiattendance-update.apk" && apk.isFile)
                    launchUpdateInstaller(apk)
                }
            }
        }
        if (readerRequested) {
            NfcAdapter.getDefaultAdapter(this)?.takeIf { it.isEnabled }?.let {
                enableDiagnosticsReader(it)
            }
        }
        if (turnstileRequested && Build.VERSION.SDK_INT >= 35) {
            NfcAdapter.getDefaultAdapter(this)?.takeIf { it.isEnabled }?.let {
                try {
                    val mode = startTurnstileProbeOrFallback(it)
                    turnstileChannel?.invokeMethod("modeChanged", mode)
                } catch (_: Exception) {
                    turnstileRequested = false
                }
            }
        }
    }
}
