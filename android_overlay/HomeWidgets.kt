package ru.meshup.meshup_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

private const val PREFS = "meshup_home_widgets"
private const val SNAPSHOT = "snapshot"

enum class DiaryWidget(val title: String, val receiver: Class<out AppWidgetProvider>) {
    SCHEDULE("Расписание", ScheduleWidget::class.java),
    MARKS("Последние оценки", MarksWidget::class.java),
    GRAPH("Средний балл", GraphWidget::class.java);

    fun component(context: Context) = ComponentName(context, receiver)
}

class HomeWidgetBridge(private val activity: MainActivity) {
    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "meshup/home-widgets").setMethodCallHandler { call, result ->
            val manager = AppWidgetManager.getInstance(activity)
            when (call.method) {
                "publish" -> {
                    val payload = call.arguments as? String
                    if (payload == null || payload.length > 65536) {
                        result.error("snapshot", "Invalid widget snapshot", null)
                        return@setMethodCallHandler
                    }
                    val editor = activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    if (payload.isEmpty()) editor.remove(SNAPSHOT) else editor.putString(SNAPSHOT, payload)
                    editor.apply()
                    for (widget in DiaryWidget.values()) {
                        val ids = manager.getAppWidgetIds(widget.component(activity))
                        if (ids.isNotEmpty()) manager.updateAppWidget(ids, widgetViews(activity, widget))
                    }
                    result.success(null)
                }
                "pin" -> {
                    val widget = DiaryWidget.values().firstOrNull {
                        it.name.equals(call.arguments as? String, ignoreCase = true)
                    }
                    val requested = try {
                        widget != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            manager.isRequestPinAppWidgetSupported &&
                            manager.requestPinAppWidget(widget.component(activity), null, null)
                    } catch (_: IllegalStateException) {
                        false
                    }
                    result.success(requested)
                }
                else -> result.notImplemented()
            }
        }
    }
}

abstract class DiaryWidgetProvider(private val kind: DiaryWidget) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, widgetViews(context, kind))
    }
}

class ScheduleWidget : DiaryWidgetProvider(DiaryWidget.SCHEDULE)
class MarksWidget : DiaryWidgetProvider(DiaryWidget.MARKS)
class GraphWidget : DiaryWidgetProvider(DiaryWidget.GRAPH)

private fun widgetViews(context: Context, kind: DiaryWidget): RemoteViews {
    val snapshot = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(SNAPSHOT, null)
        ?.let { runCatching { JSONObject(it) }.getOrNull() }
    val views = RemoteViews(context.packageName, R.layout.meshup_home_widget)
    val open = PendingIntent.getActivity(
        context, 0,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
    views.setOnClickPendingIntent(R.id.mesh_widget_root, open)
    views.setTextViewText(R.id.mesh_widget_title, kind.title)
    views.setViewVisibility(R.id.mesh_widget_chart, View.GONE)
    if (snapshot == null) {
        views.setTextViewText(R.id.mesh_widget_lines, "Включи данные в настройках МЭШап")
        return views
    }

    when (kind) {
        DiaryWidget.SCHEDULE -> {
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(Date())
            val schedule = snapshot.optJSONObject("schedule")
            val day = schedule?.keys()?.asSequence()?.filter { it >= today }?.minOrNull()
            if (day != null) {
                views.setTextViewText(R.id.mesh_widget_title, "Расписание · ${shortDate(day)}")
                views.setTextViewText(R.id.mesh_widget_lines, lines(schedule?.optJSONArray(day)))
            } else {
                views.setTextViewText(R.id.mesh_widget_lines, "Нет загруженных занятий")
            }
        }
        DiaryWidget.MARKS -> {
            views.setTextViewText(R.id.mesh_widget_lines,
                lines(snapshot.optJSONArray("marks")).ifEmpty { "Нет загруженных оценок" })
        }
        DiaryWidget.GRAPH -> {
            val chart = snapshot.optJSONArray("points")
            val subject = snapshot.optString("subject")
            val title = snapshot.optString("caption").ifBlank { kind.title }
            views.setTextViewText(R.id.mesh_widget_title, title)
            if (chart == null || chart.length() == 0) {
                views.setTextViewText(R.id.mesh_widget_lines, if (subject.isEmpty())
                    "Выбери предмет в настройках" else "$subject · нет оценок за период")
            } else {
                val last = chart.getJSONArray(chart.length() - 1)
                val first = chart.getJSONArray(0)
                val score = String.format(Locale.forLanguageTag("ru"), "%.2f", last.getDouble(1))
                val dates = if (first.getString(0) == last.getString(0)) shortDate(last.getString(0))
                    else "${shortDate(first.getString(0))} – ${shortDate(last.getString(0))}"
                views.setTextViewText(R.id.mesh_widget_lines, "$subject · $score\n$dates")
                views.setImageViewBitmap(R.id.mesh_widget_chart, drawAverage(chart))
                views.setContentDescription(R.id.mesh_widget_chart, "График среднего балла по шкале от 2 до 5")
                views.setViewVisibility(R.id.mesh_widget_chart, View.VISIBLE)
            }
        }
    }
    return views
}

private fun lines(rows: JSONArray?): String = (0 until (rows?.length() ?: 0))
    .joinToString("\n") { rows!!.getString(it) }

private fun shortDate(date: String): String = "${date.substring(8, 10)}.${date.substring(5, 7)}"

private fun drawAverage(rows: JSONArray): Bitmap {
    val width = 460
    val height = 118
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    val pad = 7f
    val filenameDate = SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }
    val dates = (0 until rows.length()).map {
        filenameDate.parse(rows.getJSONArray(it).getString(0))!!.time
    }
    val range = dates.last() - dates.first()
    paint.color = Color.rgb(174, 187, 225)
    paint.strokeWidth = 1.5f
    for (grade in 2..5) {
        val y = pad + (5 - grade) * (height - 2 * pad) / 3
        canvas.drawLine(pad, y, width - pad, y, paint)
    }
    paint.color = Color.rgb(47, 70, 147)
    paint.strokeWidth = 3.5f
    paint.strokeCap = Paint.Cap.ROUND
    var prevX = 0f
    var prevY = 0f
    for (i in dates.indices) {
        val value = rows.getJSONArray(i).getDouble(1).coerceIn(2.0, 5.0)
        val x = if (range == 0L) width / 2f
            else pad + (dates[i] - dates.first()).toFloat() / range * (width - 2 * pad)
        val y = pad + (5 - value).toFloat() * (height - 2 * pad) / 3
        if (i > 0) canvas.drawLine(prevX, prevY, x, y, paint)
        canvas.drawCircle(x, y, 4f, paint)
        prevX = x
        prevY = y
    }
    return bitmap
}
