package com.svaram.app.widget

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import com.svaram.app.MainActivity

/** The non-exported widget entry point hands the tap to the foreground app. */
class WidgetRecordActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestedAt = SystemClock.elapsedRealtime()
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
    }

    companion object {
        private var requestedAt: Long? = null

        fun hasRequest(): Boolean =
            requestedAt?.let { SystemClock.elapsedRealtime() - it < 60_000L } ?: false

        fun takeRequest(): Boolean {
            val requested = hasRequest()
            requestedAt = null
            return requested
        }
    }
}
