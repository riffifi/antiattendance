package org.ytc.antiattendance

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject

/** Account-scoped metadata only. Credentials stay in Flutter's secure store. */
internal object AppAlertsScheduler {
    const val JOB = 7501
    const val NOTICE = 7502
    const val ACTION_OPEN = "org.ytc.antiattendance.OPEN_ALERT"
    private const val PREFIX = "aa-alert:"
    private const val LIMIT = 100
    private val kinds = setOf("passRequest", "passGranted", "passRevoked", "requestUpdated", "classReminder", "signIn")
    fun prefs(context: Context) = context.getSharedPreferences("app_alerts_v1", Context.MODE_PRIVATE)
    fun revision(context: Context) = StudySummaryScheduler.prefs(context).getLong("revision", 0L)
    private fun array(raw: String?) = try { JSONArray(raw ?: "[]") } catch (_: Exception) { JSONArray() }
    private fun objectValue(raw: String?) = try { JSONObject(raw ?: "{}") } catch (_: Exception) { JSONObject() }
    private fun rows(value: JSONArray): List<JSONObject> = (0 until value.length()).mapNotNull { value.optJSONObject(it) }
    private fun options(context: Context) = objectValue(prefs(context).getString("options", null))
    private fun enabled(value: JSONObject) = value.optBoolean("requests") || value.optBoolean("classes") || value.optBoolean("signIn")
    fun permission(context: Context) = (Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) && NotificationManagerCompat.from(context).areNotificationsEnabled()
    fun exact(context: Context) = Build.VERSION.SDK_INT < 31 || context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    private fun tag(scope: String, id: String) = "$PREFIX$scope:$id"
    private fun alarm(context: Context, id: String): PendingIntent = PendingIntent.getBroadcast(context, 0,
        Intent(context, AppAlertReceiver::class.java).setData(Uri.parse("antiattendance://class-alert/${Uri.encode(id)}")).putExtra("id", id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    @Synchronized fun state(context: Context, requestedScope: String): Map<String, Any?> {
        val store = prefs(context)
        val same = store.getString("scope", "") == requestedScope && requestedScope.isNotBlank()
        return mapOf("revision" to revision(context), "version" to store.getLong("version", 0L),
            "scope" to if (same) requestedScope else "", "permission" to permission(context), "exact" to exact(context),
            "options" to jsonMap(options(context)), "channels" to channelStatus(context),
            "baseline" to if (same) jsonMap(objectValue(store.getString("baseline", null))) else emptyMap<String, Any?>(),
            "inbox" to if (same) rows(array(store.getString("inbox", null))).map(::jsonMap) else emptyList<Any>(),
            "tasks" to if (same) rows(array(store.getString("tasks", null))).map(::jsonMap) else emptyList<Any>())
    }

    private fun jsonMap(value: JSONObject): Map<String, Any?> = value.keys().asSequence().associateWith { key ->
        when (val entry = value.opt(key)) {
            JSONObject.NULL -> null
            is JSONObject -> jsonMap(entry)
            is JSONArray -> (0 until entry.length()).map { index -> when (val item = entry.opt(index)) { JSONObject.NULL -> null; is JSONObject -> jsonMap(item); else -> item } }
            else -> entry
        }
    }

    /** Explicit foreground configuration; background workers may never change it. */
    @Synchronized fun configure(context: Context, scope: String, requestedRevision: Long, expectedVersion: Long, value: Map<*, *>?): Boolean {
        if (requestedRevision != revision(context) || !scope.matches(Regex("[a-f0-9]{64}"))) return false
        val store = prefs(context)
        if (expectedVersion != store.getLong("version", 0L)) return false
        if (store.getString("scope", "") != scope) reset(context)
        val previous = options(context)
        val source = JSONObject(value ?: emptyMap<String, Any>())
        val lead = source.optInt("leadMinutes", 10).takeIf { it in listOf(5, 10, 15, 30) } ?: 10
        val next = JSONObject().put("requests", source.optBoolean("requests")).put("classes", source.optBoolean("classes"))
            .put("signIn", source.optBoolean("signIn")).put("leadMinutes", lead).put("copy", source.optJSONObject("copy") ?: JSONObject())
        if (previous.optBoolean("classes") && !next.optBoolean("classes")) cancelAlarms(context)
        store.edit().putString("scope", scope).putString("options", next.toString())
            .putLong("version", expectedVersion + 1L).apply()
        scheduleJob(context)
        return true
    }

    /** A compare-and-set prevents older foreground/background snapshots winning. */
    @Synchronized fun commit(context: Context, scope: String, requestedRevision: Long, expectedVersion: Long,
        expectedGeneration: Long, baseline: Map<*, *>, events: List<*>, tasks: List<*>?): Boolean {
        val store = prefs(context)
        if (requestedRevision != revision(context) || scope != store.getString("scope", "") || scope.isBlank() ||
            expectedVersion != store.getLong("version", 0L) || expectedGeneration != objectValue(store.getString("baseline", null)).optLong("generation", 0L)) return false
        val nextBaseline = JSONObject(baseline)
        require(nextBaseline.optLong("generation", -1L) == expectedGeneration + 1L)
        require(events.size <= 200 && (tasks == null || tasks.size <= 40))
        val freshEvents = events.map { validate(JSONObject(it as Map<*, *>)) }
        val nextTasks = tasks?.map { validate(JSONObject(it as Map<*, *>)).also { task -> require(task.optString("kind") == "classReminder" && task.optLong("expiresAt") > task.optLong("at")) } }
        val now = System.currentTimeMillis()
        val inbox = rows(array(store.getString("inbox", null))).filter { now - it.optLong("at") <= 30L * 24 * 60 * 60 * 1000 }.toMutableList()
        val added = mutableListOf<JSONObject>()
        val delivered = delivered(context)
        for (event in freshEvents) if (!delivered.has(event.getString("id"))) {
            delivered.put(event.getString("id"), now)
            event.put("read", false); inbox.add(0, event); added.add(event)
        }
        if (nextTasks != null) cancelAlarms(context)
        store.edit().putString("baseline", nextBaseline.toString()).putString("inbox", JSONArray(inbox.take(LIMIT)).toString()).putString("delivered", delivered.toString())
            .apply { if (nextTasks != null) putString("tasks", JSONArray(nextTasks).toString()) }.apply()
        added.forEach { post(context, scope, it) }
        reschedule(context)
        return true
    }

    private fun validate(row: JSONObject): JSONObject {
        require(row.optString("id").matches(Regex("[a-zA-Z0-9:_-]{1,180}")))
        require(row.optString("kind") in kinds)
        require(row.optLong("at") > 0L && row.optString("title").length in 1..200 && row.optString("body").length <= 2000)
        require(row.optString("destination") in setOf("requests", "passes", "schedule", "signIn"))
        return row
    }

    private fun allowed(context: Context, kind: String): Boolean {
        val value = options(context)
        return when (kind) { "classReminder" -> value.optBoolean("classes"); "signIn" -> value.optBoolean("signIn"); else -> value.optBoolean("requests") }
    }
    private fun post(context: Context, scope: String, row: JSONObject, force: Boolean = false): Boolean {
        if (!permission(context) || (!force && !allowed(context, row.optString("kind")))) return false
        val kind = row.optString("kind")
        val channel = when (kind) { "classReminder" -> "classes"; "signIn" -> "signin"; "test" -> "test"; else -> "requests" }
        val manager = NotificationManagerCompat.from(context)
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel("aa_$channel", row.optString("channel", row.getString("title")), android.app.NotificationManager.IMPORTANCE_DEFAULT))
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel("aa_$channel")?.importance == android.app.NotificationManager.IMPORTANCE_NONE) return false
        val intent = Intent(context, MainActivity::class.java).setAction(ACTION_OPEN)
            .setData(Uri.parse("antiattendance://alert/${Uri.encode(row.getString("id"))}"))
            .putExtra("scope", scope).putExtra("revision", revision(context)).putExtra("destination", row.getString("destination")).putExtra("alertId", row.getString("id"))
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val launch = PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notice = NotificationCompat.Builder(context, "aa_$channel").setSmallIcon(R.drawable.ic_update_notification)
            .setContentTitle(row.getString("title")).setContentText(row.getString("body"))
            .setStyle(NotificationCompat.BigTextStyle().bigText(row.getString("body"))).setContentIntent(launch)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE).setAutoCancel(true).setOnlyAlertOnce(true).build()
        return try { manager.notify(tag(scope, row.getString("id")), NOTICE, notice); true } catch (_: SecurityException) { false }
    }

    private fun delivered(context: Context): JSONObject {
        val value = objectValue(prefs(context).getString("delivered", null))
        val cutoff = System.currentTimeMillis() - 30L * 24 * 60 * 60 * 1000
        val keys = value.keys().asSequence().toList()
        keys.filter { value.optLong(it) < cutoff }.forEach(value::remove)
        if (value.length() > 1000) value.keys().asSequence().toList().sortedBy { value.optLong(it) }.take(value.length() - 1000).forEach(value::remove)
        return value
    }
    fun channelStatus(context: Context): Map<String, Boolean> = mapOf("requests" to "requests", "classes" to "classes", "signIn" to "signin").mapValues { (_, key) ->
        Build.VERSION.SDK_INT < 26 || NotificationManagerCompat.from(context).getNotificationChannel("aa_$key")?.importance != android.app.NotificationManager.IMPORTANCE_NONE
    }
    @Synchronized fun test(context: Context, scope: String, title: String, body: String): Boolean {
        if (scope.isBlank() || scope != prefs(context).getString("scope", "")) return false
        return post(context, scope, JSONObject().put("id", "test:${System.currentTimeMillis()}").put("kind", "test")
            .put("title", title.take(200)).put("body", body.take(2000)).put("channel", "AA")
            .put("destination", "notifications"), true)
    }
    fun canRemindSignIn(context: Context) = options(context).optBoolean("signIn")
    fun authNeeded(context: Context) {
        val copy = options(context).optJSONObject("copy") ?: JSONObject()
        post(context, "", JSONObject().put("id", "auth:${revision(context)}").put("kind", "signIn")
            .put("title", copy.optString("signInTitle", "Sign-in needed")).put("body", copy.optString("signInBody", "Open AA to reconnect your account."))
            .put("channel", copy.optString("signIn", "Sign-in reminders")).put("destination", "signIn"))
    }
    @Synchronized fun openRequest(context: Context, intent: Intent): Map<String, String>? {
        if (intent.getLongExtra("revision", -1L) != revision(context)) return null
        val scope = intent.getStringExtra("scope") ?: return null
        val destination = intent.getStringExtra("destination") ?: return null
        if (destination !in setOf("requests", "passes", "schedule", "signIn", "notifications")) return null
        if (scope != prefs(context).getString("scope", "")) return null
        return mapOf("scope" to scope, "destination" to destination, "id" to (intent.getStringExtra("alertId") ?: ""))
    }

    private fun cancelAlarms(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        rows(array(prefs(context).getString("tasks", null))).forEach { alarms.cancel(alarm(context, it.optString("id"))) }
    }
    @Synchronized fun reschedule(context: Context) {
        if (!options(context).optBoolean("classes")) return
        val store = prefs(context)
        val now = System.currentTimeMillis()
        val history = delivered(context).keys().asSequence().toSet()
        val manager = context.getSystemService(AlarmManager::class.java)
        for (task in rows(array(store.getString("tasks", null)))) {
            val id = task.optString("id")
            if (id in history || task.optLong("expiresAt") <= now) continue
            val start = task.optJSONObject("details")?.optString("start")?.toLongOrNull() ?: continue
            if (start <= now) continue
            val at = maxOf(now + 1000L, task.optLong("at"))
            if (exact(context)) {
                try { manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(context, id)); continue }
                catch (_: SecurityException) { /* The user may revoke access between check and scheduling. */ }
            }
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(context, id))
        }
    }
    @Synchronized fun fire(context: Context, id: String) {
        val store = prefs(context)
        val scope = store.getString("scope", "") ?: ""
        if (scope.isBlank() || !options(context).optBoolean("classes")) return
        val task = rows(array(store.getString("tasks", null))).firstOrNull { it.optString("id") == id } ?: return
        val now = System.currentTimeMillis()
        val start = task.optJSONObject("details")?.optString("start")?.toLongOrNull() ?: return
        if (now >= task.optLong("expiresAt") || now > start + 5 * 60 * 1000L) return
        if (now + 1000 < task.optLong("at")) { reschedule(context); return }
        val inbox = rows(array(store.getString("inbox", null))).toMutableList()
        val delivered = delivered(context)
        if (delivered.has(id)) return
        delivered.put(id, now)
        task.put("read", false); inbox.add(0, task)
        store.edit().putString("inbox", JSONArray(inbox.take(LIMIT)).toString()).putString("delivered", delivered.toString()).apply()
        post(context, scope, task)
    }
    @Synchronized fun markRead(context: Context, scope: String, id: String?) {
        val store = prefs(context)
        if (scope != store.getString("scope", "")) return
        val inbox = rows(array(store.getString("inbox", null)))
        inbox.filter { id == null || it.optString("id") == id }.forEach { it.put("read", true) }
        store.edit().putString("inbox", JSONArray(inbox).toString()).apply()
        if (id != null) NotificationManagerCompat.from(context).cancel(tag(scope, id), NOTICE)
    }
    @Synchronized fun clearHistory(context: Context, scope: String) {
        val store = prefs(context)
        if (scope != store.getString("scope", "")) return
        rows(array(store.getString("inbox", null))).forEach { NotificationManagerCompat.from(context).cancel(tag(scope, it.optString("id")), NOTICE) }
        store.edit().remove("inbox").apply()
    }
    @Synchronized fun reset(context: Context) {
        val store = prefs(context)
        cancelAlarms(context)
        context.getSystemService(JobScheduler::class.java).cancel(JOB)
        val manager = NotificationManagerCompat.from(context)
        if (Build.VERSION.SDK_INT >= 23) manager.activeNotifications.filter { it.tag?.startsWith(PREFIX) == true }.forEach { manager.cancel(it.tag, it.id) }
        val savedOptions = store.getString("options", "{}")
        val version = store.getLong("version", 0L) + 1
        store.edit().clear().putString("options", savedOptions).putLong("version", version).apply()
    }
    fun scheduleJob(context: Context) {
        val scheduler = context.getSystemService(JobScheduler::class.java)
        if (!enabled(options(context)) || prefs(context).getString("scope", "").isNullOrBlank()) { scheduler.cancel(JOB); return }
        if (scheduler.getPendingJob(JOB) == null) scheduler.schedule(JobInfo.Builder(JOB, ComponentName(context, AppAlertsJob::class.java))
            .setPeriodic(15 * 60 * 1000L).setPersisted(true).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).build())
    }
}

class AppAlertReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action in setOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) {
            AppAlertsScheduler.reschedule(context); AppAlertsScheduler.scheduleJob(context)
        } else intent.getStringExtra("id")?.let { AppAlertsScheduler.fire(context, it) }
    }
}
