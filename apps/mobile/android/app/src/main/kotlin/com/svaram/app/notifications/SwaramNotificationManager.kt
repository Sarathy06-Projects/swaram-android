package com.svaram.app.notifications

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.svaram.app.MainActivity
import com.svaram.app.R
import com.svaram.app.permissions.PermissionManager

/**
 * Manages native Android alert channels and high-priority system notifications for Swaram.
 */
object SwaramNotificationManager {
    const val CHANNEL_ALERTS_ID = "swaram_alerts_channel"
    const val EXTRA_NOTIFICATION_ROUTE = "notification_route"
    private const val DEFAULT_TEST_NOTIFICATION_ID = 4301

    fun ensureAlertChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ALERTS_ID) != null) return

        val channel = NotificationChannel(
            CHANNEL_ALERTS_ID,
            context.getString(R.string.alerts_channel_name),
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = context.getString(R.string.alerts_channel_description)
            enableVibration(true)
            setShowBadge(true)
        }
        nm.createNotificationChannel(channel)
    }

    fun showNotification(
        context: Context,
        title: String,
        body: String,
        route: String? = "/notifications",
        notificationId: Int = DEFAULT_TEST_NOTIFICATION_ID,
    ): Boolean {
        if (!PermissionManager.hasNotificationPermission(context)) {
            return false
        }
        ensureAlertChannel(context)

        val tapIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (!route.isNullOrBlank()) {
                putExtra(EXTRA_NOTIFICATION_ROUTE, route)
            }
        }
        val tapPendingIntent = PendingIntent.getActivity(
            context,
            notificationId,
            tapIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_ALERTS_ID)
            .setSmallIcon(R.drawable.ic_swaram_stat)
            .setColor(0xFF4697CF.toInt())
            .setContentTitle(title.ifBlank { context.getString(R.string.app_name) })
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(tapPendingIntent)
            .build()

        return try {
            NotificationManagerCompat.from(context).notify(notificationId, notification)
            true
        } catch (_: SecurityException) {
            false
        }
    }
}
