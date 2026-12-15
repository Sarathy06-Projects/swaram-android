package com.svaram.app.permissions

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Manages Android SYSTEM_ALERT_WINDOW special app access checks and settings navigation.
 */
object OverlayPermissionManager {

    enum class OverlayStatus(val wireValue: String) {
        GRANTED("granted"),
        NOT_GRANTED("not_granted"),
        UNAVAILABLE("unavailable"),
    }

    fun hasOverlayPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return Settings.canDrawOverlays(context)
    }

    fun getOverlayStatus(context: Context): OverlayStatus {
        if (hasOverlayPermission(context)) {
            return OverlayStatus.GRANTED
        }

        // Android Go / low-RAM devices may disallow SYSTEM_ALERT_WINDOW completely.
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && activityManager?.isLowRamDevice == true) {
            return OverlayStatus.UNAVAILABLE
        }

        val packageIntent = buildOverlaySettingsIntent(context)
        val fallbackIntent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
        val pm = context.packageManager
        val canResolve = packageIntent.resolveActivity(pm) != null ||
            fallbackIntent.resolveActivity(pm) != null

        return if (canResolve) OverlayStatus.NOT_GRANTED else OverlayStatus.UNAVAILABLE
    }

    fun openOverlaySettings(context: Context): Boolean {
        val packageIntent = buildOverlaySettingsIntent(context)
        if (packageIntent.resolveActivity(context.packageManager) != null) {
            context.startActivity(packageIntent)
            return true
        }

        val fallbackIntent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (fallbackIntent.resolveActivity(context.packageManager) != null) {
            context.startActivity(fallbackIntent)
            return true
        }
        return false
    }

    private fun buildOverlaySettingsIntent(context: Context): Intent {
        return Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${context.packageName}"),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    }
}
