package com.svaram.app.overlay

import android.app.Activity
import android.os.Bundle
import android.widget.TextView
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.service.SvaramRecordingService

/** Start the mic from a visible activity after the user taps the copy bubble. */
class BubbleRecordingActivity : Activity() {
    private var requested = false
    private val listener = SvaramRecordingService.StatusListener { status ->
        if (status.source == SvaramRecordingService.SOURCE_OVERLAY) {
            runOnUiThread { finish() }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null || !NativeSessionStore.isCopyBubble(this)) {
            finish()
            return
        }
        setContentView(android.view.View(this))
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || requested || isFinishing) return
        requested = true
        SvaramRecordingService.addListener(listener)
        try {
            SvaramRecordingService.startRecording(this, SvaramRecordingService.SOURCE_OVERLAY)
            window.decorView.postDelayed({ if (!isFinishing && !isDestroyed) finish() }, 4000)
        } catch (_: IllegalStateException) {
            android.widget.Toast.makeText(this, "Open Swaram to start dictation", android.widget.Toast.LENGTH_SHORT).show()
            finish()
        }
    }

    override fun onDestroy() {
        SvaramRecordingService.removeListener(listener)
        super.onDestroy()
    }
}
