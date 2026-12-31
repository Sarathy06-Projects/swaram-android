package com.svaram.app

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import com.svaram.app.accessibility.SvaramAccessibilityService
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.bridge.NativeSnippet
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.notifications.SwaramNotificationManager
import com.svaram.app.overlay.SvaramOverlayService
import com.svaram.app.permissions.OverlayPermissionManager
import com.svaram.app.permissions.PermissionManager
import com.svaram.app.service.SvaramRecordingService
import com.svaram.app.widget.DictationWidget
import com.svaram.app.widget.WidgetRecordActivity
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingMicPermissionResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingTestNotificationPayload: Triple<String, String, String?>? = null
    private var pendingStartSourceAfterMic: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        SwaramNotificationManager.ensureAlertChannel(this)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
        if (WidgetRecordActivity.hasRequest()) RecordingEventBus.emit("widget_record")
    }

    private fun handleIncomingIntent(incoming: Intent?) {
        if (incoming == null) return
        if (incoming.action == ACTION_REQUEST_MIC_FOR_CAPTURE) {
            val source = incoming.getStringExtra(EXTRA_CAPTURE_SOURCE)
            incoming.action = null
            if (PermissionManager.hasMicrophonePermission(this)) {
                if (!source.isNullOrBlank()) {
                    SvaramRecordingService.startRecording(this, source = source)
                }
            } else {
                pendingStartSourceAfterMic = source
                if (PermissionManager.getMicrophoneStatus(this) == PermissionManager.MicrophoneStatus.PERMANENTLY_DENIED) {
                    PermissionManager.openAppSettings(this)
                } else {
                    PermissionManager.requestMicrophoneAndNotificationPermissions(this)
                }
            }
        }
        val route = incoming.getStringExtra(SwaramNotificationManager.EXTRA_NOTIFICATION_ROUTE)
        if (!route.isNullOrBlank()) {
            incoming.removeExtra(SwaramNotificationManager.EXTRA_NOTIFICATION_ROUTE)
            RecordingEventBus.emit("open_route", mapOf("route" to route))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.svaram.app/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getTheme" -> result.success(DictationWidget.theme(this))
                    "setTheme" -> {
                        val background = call.argument<String>("background")
                        val accent = call.argument<String>("accent")
                        if (DictationWidget.setTheme(this, background, accent)) {
                            result.success(null)
                        } else {
                            result.error("WIDGET_THEME", "Unable to save widget theme.", null)
                        }
                    }
                    "pin" -> result.success(DictationWidget.requestPin(this))
                    "hasRecordRequest" -> result.success(WidgetRecordActivity.hasRequest())
                    "takeRecordRequest" -> result.success(WidgetRecordActivity.takeRequest())
                    "syncUsage" -> {
                        DictationWidget.syncUsage(
                            this,
                            call.argument<Int>("remainingSeconds") ?: 0,
                            call.argument<Int>("allocatedSeconds") ?: 0,
                            call.argument<Number>("periodEndMs")?.toLong() ?: 0L,
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            RECORDING_EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                RecordingEventBus.attachSink(events)
            }

            override fun onCancel(arguments: Any?) {
                RecordingEventBus.attachSink(null)
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NATIVE_METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requiresPermissionSetup" -> {
                    val setup = getSharedPreferences("swaram_install_setup", MODE_PRIVATE)
                    if (!setup.contains("complete")) {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val upgraded = info.lastUpdateTime > info.firstInstallTime
                        if (!setup.edit().putBoolean("complete", upgraded).commit()) {
                            result.error("SETUP_STORAGE", "Unable to save setup state.", null)
                            return@setMethodCallHandler
                        }
                    }
                    result.success(!setup.getBoolean("complete", false))
                }
                "completePermissionSetup" -> {
                    val permissions = PermissionManager.getPermissionSnapshot(this)
                    val ready = permissions["microphone"] == true
                    result.success(ready && getSharedPreferences("swaram_install_setup", MODE_PRIVATE)
                        .edit().putBoolean("complete", true).commit())
                }
                "getPermissions" -> {
                    result.success(PermissionManager.getPermissionSnapshot(this))
                }
                "requestMicrophonePermission" -> {
                    if (pendingMicPermissionResult != null) {
                        result.error(
                            "PERMISSION_REQUEST_IN_PROGRESS",
                            "A microphone permission request is already in progress",
                            null,
                        )
                        return@setMethodCallHandler
                    }

                    val launched = PermissionManager.requestMicrophoneAndNotificationPermissions(this, includeNotifications = false)
                    if (!launched) {
                        result.success(PermissionManager.getPermissionSnapshot(this))
                    } else {
                        pendingMicPermissionResult = result
                    }
                }
                "requestNotificationPermission" -> {
                    if (pendingNotificationPermissionResult != null || pendingMicPermissionResult != null) {
                        result.error(
                            "PERMISSION_REQUEST_IN_PROGRESS",
                            "A permission request is already in progress",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    if (PermissionManager.hasNotificationPermission(this)) {
                        result.success(PermissionManager.getPermissionSnapshot(this))
                    } else if (PermissionManager.getNotificationStatus(this) ==
                        PermissionManager.NotificationStatus.PERMANENTLY_DENIED
                    ) {
                        result.success(PermissionManager.getPermissionSnapshot(this))
                    } else {
                        val launched = PermissionManager.requestNotificationPermission(this)
                        if (!launched) {
                            result.success(PermissionManager.getPermissionSnapshot(this))
                        } else {
                            pendingNotificationPermissionResult = result
                        }
                    }
                }
                "sendTestNotification" -> {
                    val title = call.argument<String>("title") ?: "Swaram notifications active"
                    val body = call.argument<String>("body")
                        ?: "Push alerts and dictation status updates are active on this device."
                    val route = call.argument<String>("route") ?: "/notifications"

                    if (PermissionManager.hasNotificationPermission(this)) {
                        val sent = SwaramNotificationManager.showNotification(
                            context = this,
                            title = title,
                            body = body,
                            route = route,
                        )
                        result.success(mapOf("sent" to sent, "granted" to true))
                    } else if (PermissionManager.getNotificationStatus(this) ==
                        PermissionManager.NotificationStatus.PERMANENTLY_DENIED
                    ) {
                        PermissionManager.openAppSettings(this)
                        result.success(mapOf("sent" to false, "granted" to false, "openedSettings" to true))
                    } else {
                        if (pendingNotificationPermissionResult != null) {
                            result.success(mapOf("sent" to false, "granted" to false))
                        } else {
                            pendingTestNotificationPayload = Triple(title, body, route)
                            val launched = PermissionManager.requestNotificationPermission(this)
                            if (!launched) {
                                pendingTestNotificationPayload = null
                                result.success(mapOf("sent" to false, "granted" to false))
                            } else {
                                pendingNotificationPermissionResult = result
                            }
                        }
                    }
                }
                "manageSubscriptions" -> {
                    val url = android.net.Uri.parse("https://play.google.com/store/account/subscriptions")
                    try {
                        startActivity(Intent(Intent.ACTION_VIEW, url))
                        result.success(null)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.error("PLAY_UNAVAILABLE", "Google Play unavailable", null)
                    }
                }
                "openAppSettings" -> {
                    PermissionManager.openAppSettings(this)
                    result.success(true)
                }
                "openOverlaySettings" -> {
                    val opened = OverlayPermissionManager.openOverlaySettings(this)
                    if (opened) {
                        result.success(true)
                    } else {
                        result.error(
                            "OVERLAY_SETTINGS_UNAVAILABLE",
                            "Overlay settings screen is unavailable on this device",
                            null,
                        )
                    }
                }
                "disableAccessibilityAssistant" -> result.success(SvaramAccessibilityService.turnOff())
                "openAccessibilitySettings" -> {
                    val opened = PermissionManager.openAccessibilitySettings(this)
                    if (opened) {
                        result.success(true)
                    } else {
                        result.error(
                            "ACCESSIBILITY_SETTINGS_UNAVAILABLE",
                            "Accessibility settings screen is unavailable on this device",
                            null,
                        )
                    }
                }
                "isCopyBubble" -> result.success(NativeSessionStore.isCopyBubble(this))
                "setCopyBubble" -> {
                    val enabled = call.arguments == true
                    NativeSessionStore.preferCopyBubble(this, enabled)
                    if (enabled && !OverlayPermissionManager.hasOverlayPermission(this)) {
                        result.error("OVERLAY_PERMISSION_DENIED", "Allow display over other apps first.", null)
                    } else {
                        if (enabled) {
                            SvaramAccessibilityService.turnOff()
                            SvaramOverlayService.enableCopyBubble(this)
                        } else {
                            SvaramOverlayService.releaseCopyBubble(this)
                            stopService(Intent(this, SvaramOverlayService::class.java))
                        }
                        result.success(true)
                    }
                }
                "showOverlayBubble" -> {
                    if (!OverlayPermissionManager.hasOverlayPermission(this)) {
                        result.error(
                            "OVERLAY_PERMISSION_DENIED",
                            "Overlay permission not granted",
                            null,
                        )
                    } else {
                        SvaramOverlayService.show(this)
                        result.success(true)
                    }
                }
                "hideOverlayBubble" -> {
                    SvaramOverlayService.hide(this)
                    result.success(true)
                }
                "isOverlayActive" -> {
                    result.success(
                        OverlayPermissionManager.hasOverlayPermission(this) &&
                            NativeSessionStore.isFloatingBubbleEnabled(this),
                    )
                }
                "startRecording" -> {
                    if (!PermissionManager.hasMicrophonePermission(this)) {
                        if (PermissionManager.getMicrophoneStatus(this) ==
                            PermissionManager.MicrophoneStatus.PERMANENTLY_DENIED
                        ) {
                            PermissionManager.openAppSettings(this)
                        } else {
                            PermissionManager.requestMicrophoneAndNotificationPermissions(this)
                        }
                        result.error(
                            "MICROPHONE_PERMISSION_DENIED",
                            "Microphone permission is required to record. Please allow Microphone access.",
                            null,
                        )
                    } else {
                        SvaramRecordingService.startRecording(
                            this,
                            source = SvaramRecordingService.SOURCE_APP,
                        )
                        result.success(true)
                    }
                }
                "pauseRecording" -> {
                    SvaramRecordingService.pauseRecording(this)
                    result.success(true)
                }
                "resumeRecording" -> {
                    SvaramRecordingService.resumeRecording(this)
                    result.success(true)
                }
                "stopRecording" -> {
                    SvaramRecordingService.stopRecording(this)
                    result.success(true)
                }
                "cancelRecording" -> {
                    SvaramRecordingService.cancelRecording(this)
                    result.success(true)
                }
                "syncNativeState" -> {
                    val apiBaseUrl = call.argument<String>("apiBaseUrl")
                    val sessionToken = call.argument<String>("sessionToken")
                    val preferredLanguage = call.argument<String>("preferredLanguage")
                    val autoPunctuation = call.argument<Boolean>("autoPunctuation")
                    val maxRecordingSeconds = call.argument<Int>("maxRecordingSeconds")
                    val saveHistory = call.argument<Boolean>("saveHistory")
                    val hapticFeedback = call.argument<Boolean>("hapticFeedback")
                    NativeSessionStore.saveSessionConfig(
                        context = this,
                        apiBaseUrl = apiBaseUrl,
                        sessionToken = sessionToken,
                        preferredLanguage = preferredLanguage,
                        autoPunctuation = autoPunctuation,
                        maxRecordingSeconds = maxRecordingSeconds,
                        saveHistory = saveHistory,
                        hapticFeedback = hapticFeedback,
                    )
                    result.success(true)
                }
                "clearNativeSession" -> {
                    if (NativeSessionStore.isCopyBubble(this)) {
                        SvaramOverlayService.releaseCopyBubble(this)
                        stopService(Intent(this, SvaramOverlayService::class.java))
                    }
                    NativeSessionStore.clearSessionToken(this)
                    DictationWidget.clearUsage(this)
                    result.success(true)
                }
                "loadSpeechPreferences" -> {
                    result.success(NativeSessionStore.getSpeechPreferencesMap(this))
                }
                "saveSpeechPreferences" -> {
                    @Suppress("UNCHECKED_CAST")
                    val prefs = call.arguments as? Map<String, Any?> ?: emptyMap()
                    NativeSessionStore.saveSpeechPreferencesMap(this, prefs)
                    if (!NativeSessionStore.isFloatingBubbleEnabled(this)) {
                        SvaramOverlayService.hide(this)
                    } else {
                        SvaramOverlayService.refreshIfActive(this)
                    }
                    SvaramAccessibilityService.recheckContext()
                    result.success(true)
                }
                "loadAllNotes" -> {
                    result.success(NativeSessionStore.getAllNotes(this))
                }
                "saveAllNotes" -> {
                    val rawList = call.argument<List<Map<String, Any?>>>("notes") ?: emptyList()
                    NativeSessionStore.saveAllNotes(this, rawList)
                    SvaramOverlayService.refreshIfActive(this)
                    result.success(true)
                }
                "syncSnippets" -> {
                    val rawList = call.argument<List<Map<String, Any?>>>("snippets") ?: emptyList()
                    val parsed = rawList.mapNotNull { item ->
                        val title = (item["title"] as? String)?.trim() ?: return@mapNotNull null
                        val body = (item["body"] as? String)?.trim() ?: return@mapNotNull null
                        if (title.isEmpty() || body.isEmpty()) return@mapNotNull null
                        NativeSnippet(title, body)
                    }
                    NativeSessionStore.savePinnedSnippets(this, parsed)
                    SvaramOverlayService.refreshIfActive(this)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            PermissionManager.REQUEST_MIC_AND_NOTIFICATIONS -> {
                val snapshot = PermissionManager.getPermissionSnapshot(this)
                val pending = pendingMicPermissionResult
                pendingMicPermissionResult = null
                pending?.success(snapshot)
                RecordingEventBus.emit("permissions_changed", snapshot)

                val queuedSource = pendingStartSourceAfterMic
                pendingStartSourceAfterMic = null
                if (!queuedSource.isNullOrBlank() && PermissionManager.hasMicrophonePermission(this)) {
                    SvaramRecordingService.startRecording(this, source = queuedSource)
                }
            }
            PermissionManager.REQUEST_NOTIFICATIONS_ONLY -> {
                val snapshot = PermissionManager.getPermissionSnapshot(this)
                val pendingTest = pendingTestNotificationPayload
                pendingTestNotificationPayload = null
                val pending = pendingNotificationPermissionResult
                pendingNotificationPermissionResult = null
                RecordingEventBus.emit("permissions_changed", snapshot)

                if (pendingTest != null) {
                    val granted = PermissionManager.hasNotificationPermission(this)
                    val sent = if (granted) {
                        SwaramNotificationManager.showNotification(
                            context = this,
                            title = pendingTest.first,
                            body = pendingTest.second,
                            route = pendingTest.third,
                        )
                    } else {
                        false
                    }
                    pending?.success(mapOf("sent" to sent, "granted" to granted))
                } else {
                    pending?.success(snapshot)
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        if (NativeSessionStore.wantsCopyBubble(this)) {
            if (OverlayPermissionManager.hasOverlayPermission(this)) SvaramOverlayService.enableCopyBubble(this)
            else {
                SvaramOverlayService.releaseCopyBubble(this)
                stopService(Intent(this, SvaramOverlayService::class.java))
            }
        }
        val snapshot = PermissionManager.getPermissionSnapshot(this)
        RecordingEventBus.emit("permissions_changed", snapshot)
        SvaramAccessibilityService.recheckContext()
        val queuedSource = pendingStartSourceAfterMic
        if (!queuedSource.isNullOrBlank() && PermissionManager.hasMicrophonePermission(this)) {
            pendingStartSourceAfterMic = null
            SvaramRecordingService.startRecording(this, source = queuedSource)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            // Refreshes immediately after system permission dialogs close.
            RecordingEventBus.emit("permissions_changed", PermissionManager.getPermissionSnapshot(this))
            SvaramAccessibilityService.recheckContext()
        }
    }

    companion object {
        private const val NATIVE_METHOD_CHANNEL = "com.svaram.app/native"
        private const val RECORDING_EVENT_CHANNEL = "com.svaram.app/recording_events"
        const val ACTION_REQUEST_MIC_FOR_CAPTURE = "com.svaram.app.action.REQUEST_MIC_FOR_CAPTURE"
        const val EXTRA_CAPTURE_SOURCE = "capture_source"

        fun launchForOnTheSpotMic(context: Context, source: String) {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_REQUEST_MIC_FOR_CAPTURE
                putExtra(EXTRA_CAPTURE_SOURCE, source)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            }
            context.startActivity(intent)
        }
    }
}
