package com.invtracker.inv_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * The 2x1 home-screen widget: net worth and the next payout.
 *
 * It draws only the few strings the app last stored (see [store]). In privacy
 * mode, or when signed out, the app stores no figures at all, so there is
 * nothing here to hide by mistake.
 */
class InvWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, render(context))
    }

    companion object {
        private const val PREFS = "inv_home_widget"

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
            for (id in ids) manager.updateAppWidget(id, render(context))
        }

        private fun render(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.widget_inv)
            val state = prefs.getString("state", "signedOut")
            val title: String
            val line1: String
            var line2: String? = null
            when (state) {
                "ready" -> {
                    title = context.getString(R.string.widget_net_worth)
                    line1 = prefs.getString("netWorth", null)
                        ?: context.getString(R.string.widget_no_value)
                    line2 = prefs.getString("next", null)
                        ?.let { context.getString(R.string.widget_next, it) }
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
            views.setTextViewText(R.id.widget_line2, line2 ?: "")
            views.setViewVisibility(R.id.widget_line2, if (line2 == null) View.GONE else View.VISIBLE)
            views.setContentDescription(
                R.id.widget_root,
                listOfNotNull(title, line1, line2).joinToString(". ")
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
