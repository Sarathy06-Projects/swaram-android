package com.svaram.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import com.svaram.app.MainActivity
import com.svaram.app.R

class DictationWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(context))
    }

    companion object {
        private const val PREFS = "swaram_dictation_widget"
        private val backgrounds = mapOf(
            "ocean" to R.drawable.widget_background_ocean,
            "ink" to R.drawable.widget_background_ink,
            "plum" to R.drawable.widget_background_plum,
        )
        private val accents = mapOf(
            "sky" to R.drawable.widget_accent_sky,
            "mint" to R.drawable.widget_accent_mint,
            "peach" to R.drawable.widget_accent_peach,
            "lilac" to R.drawable.widget_accent_lilac,
        )

        private fun prefs(context: Context) =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun theme(context: Context): Map<String, String> =
            mapOf(
                "background" to (prefs(context).getString("background", null) ?: "ocean"),
                "accent" to (prefs(context).getString("accent", null) ?: "sky"),
            )

        fun setTheme(context: Context, background: String?, accent: String?): Boolean {
            if (background !in backgrounds || accent !in accents) return false
            prefs(context).edit().putString("background", background).putString("accent", accent).apply()
            updateAll(context)
            return true
        }

        fun requestPin(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context)
            return manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(ComponentName(context, DictationWidget::class.java), null, null)
        }

        fun syncUsage(context: Context, remainingSeconds: Int, allocatedSeconds: Int, periodEndMs: Long) {
            prefs(context).edit()
                .putInt("remainingSeconds", remainingSeconds.coerceAtLeast(0))
                .putInt("allocatedSeconds", allocatedSeconds.coerceAtLeast(0))
                .putLong("periodEndMs", periodEndMs)
                .apply()
            updateAll(context)
        }

        fun clearUsage(context: Context) {
            prefs(context).edit().remove("remainingSeconds").remove("allocatedSeconds").remove("periodEndMs").apply()
            updateAll(context)
        }

        private fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, DictationWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val preferences = prefs(context)
            val theme = theme(context)
            val total = preferences.getInt("allocatedSeconds", 0)
            val remaining = preferences.getInt("remainingSeconds", 0).coerceAtMost(total)
            val endMs = preferences.getLong("periodEndMs", 0L)
            val hasUsage = preferences.contains("remainingSeconds") &&
                (endMs == 0L || endMs > System.currentTimeMillis())
            val label = if (hasUsage) {
                context.getString(R.string.widget_usage_remaining, duration(context, remaining), duration(context, total))
            } else {
                context.getString(R.string.widget_usage_unknown)
            }
            val progress = if (hasUsage && total > 0) (remaining * 100L / total).toInt() else 0
            val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            val open = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val record = Intent(context, WidgetRecordActivity::class.java)

            return RemoteViews(context.packageName, R.layout.dictation_widget).apply {
                setInt(R.id.widget_card, "setBackgroundResource", backgrounds[theme["background"]] ?: R.drawable.widget_background_ocean)
                setInt(R.id.widget_record, "setBackgroundResource", accents[theme["accent"]] ?: R.drawable.widget_accent_sky)
                setTextViewText(R.id.widget_usage, label)
                setProgressBar(R.id.widget_usage_bar, 100, progress, false)
                setOnClickPendingIntent(R.id.widget_card, PendingIntent.getActivity(context, 0, open, flags))
                setOnClickPendingIntent(R.id.widget_record, PendingIntent.getActivity(context, 0, record, flags))
            }
        }

        private fun duration(context: Context, seconds: Int): String = when {
            seconds >= 3_600 -> context.getString(R.string.widget_duration_hours_minutes, seconds / 3_600, seconds / 60 % 60)
            seconds >= 60 && seconds % 60 == 0 -> context.getString(R.string.widget_duration_minutes, seconds / 60)
            seconds >= 60 -> context.getString(R.string.widget_duration_minutes_seconds, seconds / 60, seconds % 60)
            else -> context.getString(R.string.widget_duration_seconds, seconds)
        }
    }
}
