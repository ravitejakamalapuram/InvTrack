package com.invtracker.inv_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import java.util.Calendar
import java.util.TimeZone
import android.widget.RemoteViews

/**
 * The 2x1 home-screen widget: net worth and the next payout.
 *
 * It draws only the few strings the app last stored (see [store]). In privacy
 * mode, or when signed out, the app stores no figures at all, so there is
 * nothing here to hide by mistake. A small widget shows the next event with a
 * countdown; stretched to 2+ rows it lists the next three.
 */
class InvWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, render(context, manager, id))
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) {
        manager.updateAppWidget(id, render(context, manager, id))
    }

    companion object {
        private const val PREFS = "inv_home_widget"
        private const val MAX_STORED = 10 // events the app sends (Dart: maxStored)
        private const val MAX_SHOWN = 3

        /** Replaces everything stored, then redraws every placed widget. */
        fun store(context: Context, values: Map<String, String>) {
            // clear() first: a state with fewer keys must not leave old
            // figures behind.
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .clear()
                .apply { values.forEach { (k, v) -> putString(k, v) } }
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, InvWidgetProvider::class.java))
            for (id in ids) manager.updateAppWidget(id, render(context, manager, id))
        }

        private const val LIST_MIN_HEIGHT_DP = 130 // title, value and four rows need about 126dp
        private val ROWS = listOf(R.id.widget_row1, R.id.widget_row2, R.id.widget_row3, R.id.widget_row4)

        /** Whole days from today (phone's date) to [iso] (yyyy-MM-dd), or null. */
        private fun daysUntil(iso: String): Int? {
            val p = iso.split("-").mapNotNull { it.toIntOrNull() }
            if (p.size != 3) return null
            val now = Calendar.getInstance()
            val today = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
                clear(); set(now.get(Calendar.YEAR), now.get(Calendar.MONTH), now.get(Calendar.DAY_OF_MONTH))
            }
            val day = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
                clear(); set(p[0], p[1] - 1, p[2])
            }
            return ((day.timeInMillis - today.timeInMillis) / 86_400_000L).toInt()
        }

        private fun countdown(context: Context, iso: String): String {
            val d = daysUntil(iso) ?: return iso
            return when {
                d <= 0 -> context.getString(R.string.widget_today)
                d == 1 -> context.getString(R.string.widget_tomorrow)
                else -> context.resources.getQuantityString(R.plurals.widget_in_days, d, d)
            }
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int): RemoteViews {
            val minHeight = manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            val list = minHeight >= LIST_MIN_HEIGHT_DP
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(
                context.packageName,
                if (list) R.layout.widget_inv_list else R.layout.widget_inv
            )
            val state = prefs.getString("state", "signedOut")
            val title: String
            val line1: String
            val events = mutableListOf<String>()
            var attention: String? = null
            var netWorthUnknown = false
            when (state) {
                "ready" -> {
                    title = context.getString(R.string.widget_net_worth)
                    line1 = prefs.getString("netWorth", null)
                        ?: context.getString(R.string.widget_no_value)
                    for (n in 1..MAX_STORED) {
                        val name = prefs.getString("name$n", null) ?: break
                        val date = prefs.getString("date$n", null) ?: break
                        // The app is not running to drop an event that has
                        // passed since the last update, so it is dropped here.
                        if ((daysUntil(date) ?: 0) < 0) continue
                        if (events.size >= MAX_SHOWN) break
                        events += context.getString(R.string.widget_event, name, countdown(context, date))
                    }
                    val awaiting = prefs.getString("awaiting", null)?.toIntOrNull() ?: 0
                    // Maturities that passed since the last sync count too.
                    val passed = prefs.getString("maturities", null)
                        ?.split(",")?.count { (daysUntil(it) ?: 0) < 0 } ?: 0
                    val matured = (prefs.getString("matured", null)?.toIntOrNull() ?: 0) + passed
                    val parts = mutableListOf<String>()
                    if (awaiting > 0) parts += context.resources.getQuantityString(R.plurals.widget_awaiting, awaiting, awaiting)
                    if (matured > 0) parts += context.resources.getQuantityString(R.plurals.widget_matured, matured, matured)
                    if (parts.isNotEmpty()) attention = parts.joinToString(", ")
                    netWorthUnknown = prefs.getString("netWorth", null) == null
                }
                "unavailable" -> {
                    title = context.getString(R.string.widget_app_name)
                    line1 = context.getString(R.string.widget_open_app_refresh)
                }
                "hidden" -> {
                    title = context.getString(R.string.widget_hidden_title)
                    line1 = context.getString(R.string.widget_open_app_view)
                }
                else -> {
                    title = context.getString(R.string.widget_app_name)
                    line1 = context.getString(R.string.widget_open_app_signed_out)
                }
            }
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_line1, line1)
            // Rows: up to three events, then the attention line. The small size
            // has one row: the attention line when the net worth is a dash
            // (it says why), else the next event, else the attention line.
            val lines = if (list) events + listOfNotNull(attention)
            else listOfNotNull(
                if (netWorthUnknown && attention != null) attention else events.firstOrNull() ?: attention
            )
            if (list) {
                for ((index, rowId) in ROWS.withIndex()) {
                    val text = lines.getOrNull(index)
                    views.setTextViewText(rowId, text ?: "")
                    views.setViewVisibility(rowId, if (text == null) View.GONE else View.VISIBLE)
                }
            } else {
                val first = lines.firstOrNull()
                views.setTextViewText(R.id.widget_line2, first ?: "")
                views.setViewVisibility(R.id.widget_line2, if (first == null) View.GONE else View.VISIBLE)
            }
            views.setContentDescription(
                R.id.widget_root,
                (listOf(title, line1) + lines).joinToString(". ")
            )
            val open = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context, 0, open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
            return views
        }
    }
}
