package com.svaram.app.permissions

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.svaram.app.accessibility.SvaramAccessibilityService

/**
 * Centralized native Android permission inspector and settings launcher.
 * Derives real OS states for Microphone, Notifications, and Overlay.
 */
object PermissionManager {
    const val REQUEST_MIC_AND_NOTIFICATIONS = 1001
    const val REQUEST_NOTIFICATIONS_ONLY = 1002
    private const val PREFS_NAME = "svaram_permission_prefs"
    private const val KEY_MIC_REQUESTED = "mic_permission_requested"
    private const val KEY_NOTIFICATION_REQUESTED = "notification_permission_requested"

    enum class MicrophoneStatus(val wireValue: String) {
        GRANTED("granted"),
        DENIED("denied"),
        PERMANENTLY_DENIED("permanently_denied"),
    }

    enum class NotificationStatus(val wireValue: String) {
        GRANTED("granted"),
        DENIED("denied"),
        PERMANENTLY_DENIED("permanently_denied"),
    }

    enum class AccessibilityStatus(val wireValue: String) {
        ENABLED("enabled"),
        DISABLED("disabled"),
    }

    fun hasMicrophonePermission(context: Context): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun hasNotificationPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun getMicrophoneStatus(activity: Activity?): MicrophoneStatus {
        if (activity == null) return MicrophoneStatus.DENIED
        if (hasMicrophonePermission(activity)) {
            return MicrophoneStatus.GRANTED
        }
        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val hasRequestedBefore = prefs.getBoolean(KEY_MIC_REQUESTED, false)
        if (!hasRequestedBefore) {
            return MicrophoneStatus.DENIED
        }
        val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(
            activity,
            Manifest.permission.RECORD_AUDIO,
        )
        return if (showRationale) {
            MicrophoneStatus.DENIED
        } else {
            MicrophoneStatus.PERMANENTLY_DENIED
        }
    }

    fun getNotificationStatus(activity: Activity?): NotificationStatus {
        if (activity == null) {
            return if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                NotificationStatus.GRANTED
            } else {
                NotificationStatus.DENIED
            }
        }
        if (hasNotificationPermission(activity)) {
            return NotificationStatus.GRANTED
        }
        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val hasRequestedBefore = prefs.getBoolean(KEY_NOTIFICATION_REQUESTED, false)
        if (!hasRequestedBefore) {
            return NotificationStatus.DENIED
        }
        val showRationale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ActivityCompat.shouldShowRequestPermissionRationale(
                activity,
                Manifest.permission.POST_NOTIFICATIONS,
            )
        } else {
            false
        }
        return if (showRationale) {
            NotificationStatus.DENIED
        } else {
            NotificationStatus.PERMANENTLY_DENIED
        }
    }

    fun getAccessibilityStatus(context: Context): AccessibilityStatus {
        return if (hasAccessibilityPermission(context)) {
            AccessibilityStatus.ENABLED
        } else {
            AccessibilityStatus.DISABLED
        }
    }

    fun hasAccessibilityPermission(context: Context): Boolean {
        if (SvaramAccessibilityService.isConnected()) return true
        val enabledFlag = try {
            Settings.Secure.getInt(
                context.contentResolver,
                Settings.Secure.ACCESSIBILITY_ENABLED,
                0,
            )
        } catch (_: Exception) {
            0
        }
        val enabledServices = try {
            Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            )
        } catch (_: Exception) {
            null
        }
        val component = ComponentName(context, SvaramAccessibilityService::class.java)
        return isAccessibilityEnabledInSettings(
            enabledFlag = enabledFlag,
            enabledServices = enabledServices,
            expectedFlat = component.flattenToString(),
            expectedShort = component.flattenToShortString(),
        )
    }

    fun isAccessibilityEnabledInSettings(
        enabledFlag: Int,
        enabledServices: String?,
        expectedFlat: String,
        expectedShort: String,
    ): Boolean {
        if (enabledFlag != 1 || enabledServices.isNullOrBlank()) return false
        return enabledServices
            .split(':')
            .asSequence()
            .map { it.trim() }
            .any { entry ->
                entry.equals(expectedFlat, ignoreCase = true) ||
                    entry.equals(expectedShort, ignoreCase = true)
            }
    }

    fun getPermissionSnapshot(activity: Activity): Map<String, Any> {
        val micStatus = getMicrophoneStatus(activity)
        val notificationStatus = getNotificationStatus(activity)
        val overlayStatus = OverlayPermissionManager.getOverlayStatus(activity)
        val accessibilityStatus = getAccessibilityStatus(activity)

        return mapOf(
            "microphoneStatus" to micStatus.wireValue,
            "notificationStatus" to notificationStatus.wireValue,
            "overlayStatus" to overlayStatus.wireValue,
            "accessibilityStatus" to accessibilityStatus.wireValue,
            "assistantState" to SvaramAccessibilityService.currentStateWireValue(),
            "microphone" to (micStatus == MicrophoneStatus.GRANTED),
            "notifications" to (notificationStatus == NotificationStatus.GRANTED),
            "overlay" to (overlayStatus == OverlayPermissionManager.OverlayStatus.GRANTED),
            "accessibility" to (accessibilityStatus == AccessibilityStatus.ENABLED),
        )
    }

    fun markMicrophoneRequested(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_MIC_REQUESTED, true)
            .apply()
    }

    fun markNotificationRequested(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_NOTIFICATION_REQUESTED, true)
            .apply()
    }

    fun requestMicrophoneAndNotificationPermissions(
        activity: Activity,
        includeNotifications: Boolean = true,
    ): Boolean {
        val missing = mutableListOf<String>()
        if (!hasMicrophonePermission(activity)) {
            missing.add(Manifest.permission.RECORD_AUDIO)
            markMicrophoneRequested(activity)
        }
        if (includeNotifications && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !hasNotificationPermission(activity)) {
            missing.add(Manifest.permission.POST_NOTIFICATIONS)
            markNotificationRequested(activity)
        }
        if (missing.isEmpty()) {
            return false
        }
        ActivityCompat.requestPermissions(
            activity,
            missing.toTypedArray(),
            REQUEST_MIC_AND_NOTIFICATIONS,
        )
        return true
    }

    fun requestNotificationPermission(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || hasNotificationPermission(activity)) {
            return false
        }
        markNotificationRequested(activity)
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATIONS_ONLY,
        )
        return true
    }

    fun openAppSettings(context: Context) {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${context.packageName}"),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    fun openAccessibilitySettings(context: Context): Boolean {
        val accIntent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (accIntent.resolveActivity(context.packageManager) != null) {
            context.startActivity(accIntent)
            return true
        }
        val fallback = Intent(Settings.ACTION_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return if (fallback.resolveActivity(context.packageManager) != null) {
            context.startActivity(fallback)
            true
        } else {
            false
        }
    }
}
