package com.svaram.app

import android.provider.Settings
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.bridge.NativeSnippet
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.ime.SvaramInputMethodService
import com.svaram.app.overlay.SvaramOverlayService
import com.svaram.app.permissions.OverlayPermissionManager
import com.svaram.app.permissions.PermissionManager
import com.svaram.app.service.SvaramRecordingService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingMicPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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

                    val launched = PermissionManager.requestMicrophoneAndNotificationPermissions(this)
                    if (!launched) {
                        result.success(PermissionManager.getPermissionSnapshot(this))
                    } else {
                        pendingMicPermissionResult = result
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
                "openKeyboardSettings" -> {
                    PermissionManager.openKeyboardSettings(this)
                    result.success(true)
                }
                "showInputMethodPicker" -> {
                    PermissionManager.showInputMethodPicker(this)
                    result.success(true)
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
                        result.error(
                            "MICROPHONE_PERMISSION_DENIED",
                            "Microphone permission not granted",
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
                "commitText" -> {
                    val text = call.argument<String>("text") ?: ""
                    val commitResult = SvaramInputMethodService.commitFromHost(text)
                    result.success(commitResult.name)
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
                    NativeSessionStore.clearSessionToken(this)
                    result.success(true)
                }
                "loadSpeechPreferences" -> {
                    result.success(NativeSessionStore.getSpeechPreferencesMap(this))
                }
                "saveSpeechPreferences" -> {
                    @Suppress("UNCHECKED_CAST")
                    val prefs = call.arguments as? Map<String, Any?> ?: emptyMap()
                    NativeSessionStore.saveSpeechPreferencesMap(this, prefs)
                    if (NativeSessionStore.isFloatingBubbleEnabled(this) && Settings.canDrawOverlays(this)) {
                        SvaramOverlayService.show(this)
                    }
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
        if (requestCode == PermissionManager.REQUEST_MIC_AND_NOTIFICATIONS) {
            val snapshot = PermissionManager.getPermissionSnapshot(this)
            val pending = pendingMicPermissionResult
            pendingMicPermissionResult = null
            pending?.success(snapshot)
            RecordingEventBus.emit("permissions_changed", snapshot)
        }
    }

    override fun onResume() {
        super.onResume()
        RecordingEventBus.emit("permissions_changed", PermissionManager.getPermissionSnapshot(this))
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            // Refreshes immediately after system dialogs such as InputMethodPicker close.
            RecordingEventBus.emit("permissions_changed", PermissionManager.getPermissionSnapshot(this))
        }
    }

    companion object {
        private const val NATIVE_METHOD_CHANNEL = "com.svaram.app/native"
        private const val RECORDING_EVENT_CHANNEL = "com.svaram.app/recording_events"
    }
}
