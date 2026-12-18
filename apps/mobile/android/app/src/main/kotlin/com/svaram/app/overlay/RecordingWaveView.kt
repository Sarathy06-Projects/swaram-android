package com.svaram.app.overlay

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.SystemClock
import android.view.View
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sqrt

/** Smooth the recorder's level samples without keeping any microphone audio. */
internal class RecordingWaveView(context: Context, private val paused: Boolean) : View(context) {
    private val density = resources.displayMetrics.density
    private val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        strokeWidth = density * 2.4f
        strokeCap = Paint.Cap.ROUND
    }
    private val peaks = floatArrayOf(3f, 7f, 11f, 17f, 21f, 14f, 18f, 11f, 7f, 3f)
    private val levels = FloatArray(peaks.size)
    private val targets = FloatArray(peaks.size)
    private var lastFrame = 0L
    private var lastSample = 0L

    fun sample(level: Double) {
        if (paused) return
        lastSample = SystemClock.uptimeMillis()
        targets.copyInto(targets, 0, 1, targets.size)
        targets[targets.lastIndex] = sqrt(level.coerceIn(0.0, 1.0)).toFloat()
        postInvalidateOnAnimation()
    }

    override fun onDraw(canvas: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        if (paused) {
            for (side in intArrayOf(-1, 1)) {
                val x = cx + side * 4 * density
                canvas.drawLine(x, cy - 7 * density, x, cy + 7 * density, ink)
            }
            return
        }

        val now = SystemClock.uptimeMillis()
        val dt = (now - lastFrame).coerceIn(1L, 32L)
        lastFrame = now
        val blend = 1f - exp(-dt / 48f)
        val quiet = now - lastSample > 160
        val spacing = minOf(5.8f * density, width / 12f)
        var moving = false
        for (i in levels.indices) {
            val target = if (quiet) 0f else targets[i]
            levels[i] += (target - levels[i]) * blend
            moving = moving || abs(target - levels[i]) > 0.005f
            val x = cx + (i - 4.5f) * spacing
            val half = (peaks[i] * (0.38f + levels[i]) - 1f) * density / 2f
            canvas.drawRoundRect(x - ink.strokeWidth / 2, cy - half - density,
                x + ink.strokeWidth / 2, cy + half + density, ink.strokeWidth, ink.strokeWidth, ink)
        }
        if (moving) postInvalidateOnAnimation()
    }
}
