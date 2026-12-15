package com.svaram.app.bridge

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Thread-safe event bus forwarding native recording and overlay events
 * to Flutter's EventChannel on the main looper.
 */
object RecordingEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attachSink(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun hasActiveListener(): Boolean = eventSink != null

    fun emit(type: String, payload: Map<String, Any?> = emptyMap()) {
        val sink = eventSink ?: return
        val event = HashMap<String, Any?>(payload.size + 1)
        event["type"] = type
        event.putAll(payload)
        mainHandler.post {
            eventSink?.success(event)
        }
    }
}
