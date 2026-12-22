package ru.meshup.meshup_app

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject

class NotificationReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_EVENT_REMINDER = "ru.meshup.meshup_app.EVENT_REMINDER"
        const val CHANNEL_ID = "meshup_events_channel"
        private const val PREFS_NAME = "meshup_scheduled_notifs"
        private const val KEY_ITEMS = "items_json"
        private const val KEY_LOCK_SCREEN_TEXT = "show_lock_screen_text"

        fun setLockScreenText(context: Context, enabled: Boolean) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            if (prefs.getBoolean(KEY_LOCK_SCREEN_TEXT, false) == enabled) return
            prefs.edit().putBoolean(KEY_LOCK_SCREEN_TEXT, enabled).apply()
            // Remove notifications already posted under a different policy.
            NotificationManagerCompat.from(context).cancelAll()
        }
        private const val MAX_SCHEDULED = 64

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "События и напоминания",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "Напоминания о ваших личных событиях и занятиях в МЭШап"
                    enableVibration(true)
                }
                nm.createNotificationChannel(channel)
            }
        }

        fun postNotification(
            context: Context,
            notifId: Int,
            title: String,
            body: String
        ) {
            ensureChannel(context)
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val contentPi = PendingIntent.getActivity(context, notifId, launchIntent, piFlags)

            val showOnLockScreen = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean(KEY_LOCK_SCREEN_TEXT, false)
            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.meshup_notification)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setVisibility(if (showOnLockScreen) NotificationCompat.VISIBILITY_PUBLIC
                    else NotificationCompat.VISIBILITY_SECRET)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setContentIntent(contentPi)
                .build()

            try {
                NotificationManagerCompat.from(context).notify(notifId, notification)
            } catch (_: SecurityException) {
            }
        }

        fun replaceScheduledAlarms(context: Context, items: List<Map<String, Any?>>) {
            cancelAllAlarms(context, clearSaved = true)
            ensureChannel(context)
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val now = System.currentTimeMillis()
            val savedArr = JSONArray()

            var count = 0
            for (item in items) {
                if (count >= MAX_SCHEDULED) break
                val id = (item["id"] as? Number)?.toInt() ?: continue
                val triggerAtMs = (item["triggerAtMs"] as? Number)?.toLong() ?: continue
                if (triggerAtMs <= now + 1000L) continue
                val title = (item["title"] as? String)?.trim().orEmpty()
                val body = (item["body"] as? String)?.trim().orEmpty()
                if (title.isEmpty()) continue

                scheduleSingle(context, am, id, triggerAtMs, title, body)
                savedArr.put(
                    JSONObject().apply {
                        put("id", id)
                        put("triggerAtMs", triggerAtMs)
                        put("title", title)
                        put("body", body)
                    }
                )
                count++
            }

            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_ITEMS, savedArr.toString())
                .apply()
        }

        fun cancelAllAlarms(context: Context, clearSaved: Boolean) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ITEMS, null)
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            if (!raw.isNullOrBlank() && am != null) {
                try {
                    val arr = JSONArray(raw)
                    for (i in 0 until arr.length()) {
                        val obj = arr.optJSONObject(i) ?: continue
                        val id = obj.optInt("id", 0)
                        if (id == 0) continue
                        val intent = Intent(context, NotificationReceiver::class.java).apply {
                            action = ACTION_EVENT_REMINDER
                        }
                        val pi = PendingIntent.getBroadcast(
                            context,
                            id,
                            intent,
                            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                        )
                        if (pi != null) {
                            am.cancel(pi)
                            pi.cancel()
                        }
                    }
                } catch (_: Exception) {
                }
            }
            if (clearSaved) {
                check(prefs.edit().remove(KEY_ITEMS).commit())
            }
        }

        fun eraseAccountNotifications(context: Context) {
            cancelAllAlarms(context, clearSaved = true)
            NotificationManagerCompat.from(context).cancelAll()
        }

        private fun restoreAfterBoot(context: Context) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_ITEMS, null) ?: return
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            ensureChannel(context)
            val now = System.currentTimeMillis()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optInt("id", 0)
                    val triggerAtMs = obj.optLong("triggerAtMs", 0L)
                    val title = obj.optString("title", "")
                    val body = obj.optString("body", "")
                    if (id != 0 && triggerAtMs > now + 1000L && title.isNotEmpty()) {
                        scheduleSingle(context, am, id, triggerAtMs, title, body)
                    }
                }
            } catch (_: Exception) {
            }
        }

        private fun scheduleSingle(
            context: Context,
            am: AlarmManager,
            id: Int,
            triggerAtMs: Long,
            title: String,
            body: String
        ) {
            val intent = Intent(context, NotificationReceiver::class.java).apply {
                action = ACTION_EVENT_REMINDER
                putExtra("id", id)
                putExtra("title", title)
                putExtra("body", body)
            }
            val pi = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED) {
            restoreAfterBoot(context.applicationContext)
            return
        }
        if (action == ACTION_EVENT_REMINDER) {
            val id = intent.getIntExtra("id", 1001)
            val title = intent.getStringExtra("title") ?: return
            val body = intent.getStringExtra("body") ?: ""
            val saved = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getString(KEY_ITEMS, null) ?: return
            val items = runCatching { JSONArray(saved) }.getOrNull() ?: return
            // A broadcast already queued before cancellation can still arrive.
            val stillScheduled = (0 until items.length()).any { index ->
                val item = items.optJSONObject(index) ?: return@any false
                item.optInt("id") == id && item.optString("title") == title &&
                    item.optString("body") == body
            }
            if (stillScheduled) postNotification(context.applicationContext, id, title, body)
        }
    }
}
