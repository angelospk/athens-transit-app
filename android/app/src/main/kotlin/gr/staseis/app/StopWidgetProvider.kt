package gr.staseis.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Build
import android.util.SizeF
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

// "Η στάση μου": the app saves each line's next arrivals as clock times (Unix s); every redraw (the
// app's scheduled updates, once a minute for half an hour) turns them into minutes from now, so the
// widget counts down without the app running. From Android 12 the launcher picks one layout per
// size: 2×1 one line (no delay: it does not fit), 4×1 two, 4×2 three, 4×3 four. The heights are what the rows need (a Pixel
// row of cells is ~105dp), so a launcher with lower cells gets fewer rows instead of clipped ones.
class StopWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = if (Build.VERSION.SDK_INT >= 31) {
                RemoteViews(
                    mapOf(
                        SizeF(110f, 60f) to views(context, widgetData, 1, false, false), // too narrow for the delay
                        SizeF(250f, 80f) to views(context, widgetData, 2, false, true),
                        SizeF(250f, 150f) to views(context, widgetData, 3, true, true),
                        SizeF(250f, 260f) to views(context, widgetData, 4, true, true),
                    )
                )
            } else {
                views(context, widgetData, 3, true, true)
            }
            appWidgetManager.updateAppWidget(id, v)
        }
    }

    private fun views(context: Context, widgetData: SharedPreferences, maxRows: Int, head: Boolean, delay: Boolean): RemoteViews {
        val now = System.currentTimeMillis() / 1000
        val stopRows = try { JSONArray(widgetData.getString("w_rows", "[]")) } catch (_: Exception) { JSONArray() }
        val placePayload = widgetData.getString("p_payload", null)?.takeIf { it.isNotBlank() }?.let {
            try { JSONObject(it) } catch (_: Exception) { null }
        }
        val placeRows = placePayload?.optJSONArray("rows") ?: JSONArray()
        val usePlace = placePayload != null && (placeRows.length() > 0 || stopRows.length() == 0)
        val rows = if (usePlace) placeRows else stopRows
        val v = RemoteViews(context.packageName, R.layout.stop_widget)
        v.setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
        val title = if (usePlace) {
            widgetData.getString("p_title", null)
                ?: placePayload?.optString("name", "")?.ifEmpty { null }
                ?: widgetData.getString("w_title", null)
        } else {
            widgetData.getString("w_title", null)
        }
        title?.let { v.setTextViewText(R.id.title, it) }
        val at = if (usePlace) {
            placePayload?.optLong("at", 0L) ?: 0L
        } else {
            (widgetData.all["w_at"] as? Number)?.toLong() ?: 0L // home_widget saves a small Dart int as Integer
        }
        val age = if (at == 0L) "" else " · " + context.getString(R.string.stop_widget_age, ((now - at) / 60).toInt())
        val baseSub = if (usePlace) {
            widgetData.getString("p_sub", null)
                ?: if (placePayload?.optBoolean("offline") == true) "Offline"
                else placePayload?.optString("label", "")?.ifEmpty { null }
                ?: widgetData.getString("w_sub", null)
        } else {
            widgetData.getString("w_sub", null)
        }
        baseSub?.let { v.setTextViewText(R.id.sub, it + age) }
        // A short widget keeps the lines: the stop's name and the age go.
        val visible = if (head) View.VISIBLE else View.GONE
        v.setViewVisibility(R.id.title, visible)
        v.setViewVisibility(R.id.sub, visible)
        v.setInt(R.id.widget_root, "setGravity", if (head) Gravity.TOP else Gravity.CENTER_VERTICAL)
        val nowText = context.getString(R.string.stop_widget_now)
        val fmt = { s: Long -> if (s < 45) nowText else context.getString(R.string.duration_min, ((s + 30) / 60).toInt()) }
        var shown = 0
        for (i in 0 until rows.length()) {
            if (shown == maxRows) break
            val r = rows.optJSONObject(i) ?: continue
            val times = r.optJSONArray("at") ?: continue
            if (times.length() == 0) continue
            val scheduled = r.optBoolean("scheduled")
            val left = (0 until times.length()).map { times.optLong(it, 0L) - now }.filter { if (scheduled) it >= 0 else it > -60 }
            if (left.isEmpty()) continue
            v.setViewVisibility(ROW[shown], View.VISIBLE)
            v.setTextViewText(LINE[shown], r.optString("line"))
            val fg = try { Color.parseColor(r.optString("fg")) } catch (_: Exception) { Color.WHITE }
            val bg = try { Color.parseColor(r.optString("bg")) } catch (_: Exception) { Color.parseColor("#24282C") }
            v.setTextColor(LINE[shown], fg)
            if (Build.VERSION.SDK_INT >= 31) v.setColorStateList(LINE[shown], "setBackgroundTintList", ColorStateList.valueOf(bg))
            else v.setInt(LINE[shown], "setBackgroundColor", bg)
            // The destination, the next bus big, the one after small: «→ Πειραιάς  2′ · 14′».
            v.setTextViewText(NOTE[shown], r.optString("note"))
            val clock = { seconds: Long -> DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.of("Europe/Athens")).format(Instant.ofEpochSecond(now + seconds)) }
            v.setTextViewText(ETA[shown], if (scheduled) clock(left[0]) else fmt(left[0]))
            v.setTextColor(ETA[shown], context.getColor(if (scheduled) R.color.widget_muted else R.color.widget_ink))
            v.setTextViewText(NEXT[shown], if (left.size > 1) "· ${if (scheduled) clock(left[1]) else fmt(left[1])}" else "")
            // «αργεί 7′» of the first bus (the app's words, saved with the row), only while that bus is still on the list
            // and the size has room for it.
            val words = r.optString("delay")
            val firstStillThere = times.optLong(0, 0L) - now > -60
            if (delay && words.isNotEmpty() && firstStillThere) {
                v.setTextViewText(DELAY[shown], words)
                v.setTextColor(DELAY[shown], context.getColor(if (r.optBoolean("late")) R.color.widget_late else R.color.widget_muted))
                v.setViewVisibility(DELAY[shown], View.VISIBLE)
            } else {
                v.setViewVisibility(DELAY[shown], View.GONE)
            }
            shown++
        }
        for (k in shown until ROW.size) v.setViewVisibility(ROW[k], View.GONE)
        return v
    }

    companion object {
        private val ROW = intArrayOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3)
        private val LINE = intArrayOf(R.id.line0, R.id.line1, R.id.line2, R.id.line3)
        private val NOTE = intArrayOf(R.id.note0, R.id.note1, R.id.note2, R.id.note3)
        private val DELAY = intArrayOf(R.id.delay0, R.id.delay1, R.id.delay2, R.id.delay3)
        private val ETA = intArrayOf(R.id.eta0, R.id.eta1, R.id.eta2, R.id.eta3)
        private val NEXT = intArrayOf(R.id.next0, R.id.next1, R.id.next2, R.id.next3)
    }
}
