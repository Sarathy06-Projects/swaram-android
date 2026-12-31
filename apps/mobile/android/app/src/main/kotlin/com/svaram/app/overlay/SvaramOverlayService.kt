package com.svaram.app.overlay

import android.annotation.SuppressLint
import android.app.Service
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import com.svaram.app.MainActivity
import com.svaram.app.R
import com.svaram.app.accessibility.InsertionOutcome
import com.svaram.app.accessibility.SvaramAccessibilityService
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.permissions.PermissionManager
import com.svaram.app.service.SvaramRecordingService
import kotlin.math.hypot

/**
 * Native Android WindowManager floating microphone bubble and compact overlay controller.
 * - Strictly owns touch DOWN/MOVE/UP state so dragging never accidentally fires long-press hide.
 * - Clamps window coordinates to visible screen insets and snaps to left or right edge.
 * - Displays Idle, Recording/Paused (with timer, Pause, Stop, Cancel), Processing, Success,
 *   and Fallback/Error overlays across other Android apps.
 */
class SvaramOverlayService : Service() {

    private enum class BubbleMode {
        IDLE,
        RECORDING,
        PAUSED,
        PROCESSING,
        SUCCESS,
        FALLBACK_CARD,
        ERROR_CARD,
        OPTIONS_MENU,
    }

    private lateinit var windowManager: WindowManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var rootContainer: FrameLayout? = null
    private var layoutParams: WindowManager.LayoutParams? = null

    private var closeTargetView: FrameLayout? = null
    private var closeTargetCircle: View? = null
    private var closeTargetIcon: TextView? = null
    private var closeTargetParams: WindowManager.LayoutParams? = null
    private var closeCenterX: Float = 0f
    private var closeCenterY: Float = 0f
    private var hoveringCloseTarget: Boolean = false

    private var bubbleMode: BubbleMode = BubbleMode.IDLE
    private var modeChangedAtMs: Long = 0L
    private var anchorBubbleX: Int = -1
    private var anchorBubbleY: Int = -1
    private var hasAnchorBubblePosition: Boolean = false
    private var lastTranscriptText: String = ""
    private var lastInsertStatus: String = ""
    private var lastErrorMessage: String = ""
    private var currentImeTopY: Int = 0
    private var currentTargetRect: Rect? = null
    private var lastStartId: Int = 0
    private var touchActive = false
    private var deferredMode: BubbleMode? = null

    private var recordingWave: RecordingWaveView? = null
    private var statusBadgeDot: View? = null

    private val autoResetRunnable = Runnable {
        if (bubbleMode == BubbleMode.SUCCESS) {
            setMode(BubbleMode.IDLE)
            if (SvaramAccessibilityService.isConnected()) {
                SvaramAccessibilityService.notifyFallbackCardClosed()
            }
        }
    }

    private val recordingStatusListener = object : SvaramRecordingService.StatusListener {
        override fun onRecordingStatusChanged(status: SvaramRecordingService.ServiceStatus) {
            mainHandler.post { handleSyncPhase(status.phase.name, status.durationMs) }
        }

        override fun onAmplitude(level: Double) {
            mainHandler.post { recordingWave?.sample(level) }
        }
    }

    override fun onBind(intent: Intent?): IBinder = android.os.Binder()

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        SvaramRecordingService.addListener(recordingStatusListener)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStartId = startId
        val copyMode = NativeSessionStore.isCopyBubble(this)
        if (copyMode && (intent?.action == ACTION_SHOW_FOR_INPUT || intent?.action == ACTION_HIDE_AUTOMATIC)) {
            return START_NOT_STICKY
        }
        if (!copyMode && SvaramAccessibilityService.overlayBlocked()) {
            hideBubbleTemporarily()
            return START_NOT_STICKY
        }
        when (intent?.action) {
            ACTION_SHOW -> {
                currentImeTopY = 0
                currentTargetRect = null
                showBubble(persistEnabled = !copyMode)
            }
            ACTION_SHOW_FOR_INPUT -> {
                currentImeTopY = intent.getIntExtra(EXTRA_IME_TOP_Y, 0)
                val l = intent.getIntExtra(EXTRA_TARGET_LEFT, -1)
                val t = intent.getIntExtra(EXTRA_TARGET_TOP, -1)
                val r = intent.getIntExtra(EXTRA_TARGET_RIGHT, -1)
                val b = intent.getIntExtra(EXTRA_TARGET_BOTTOM, -1)
                currentTargetRect = if (l >= 0 && t >= 0 && r > l && b > t) Rect(l, t, r, b) else null
                if (NativeSessionStore.isFloatingBubbleEnabled(this)) {
                    showBubble(persistEnabled = false)
                }
            }
            ACTION_HIDE -> hideBubbleAndStop()
            ACTION_HIDE_AUTOMATIC -> {
                val force = intent.getBooleanExtra(EXTRA_FORCE_HIDE, false)
                currentImeTopY = 0
                currentTargetRect = null
                val busy = bubbleMode == BubbleMode.RECORDING ||
                    bubbleMode == BubbleMode.PAUSED ||
                    bubbleMode == BubbleMode.PROCESSING ||
                    bubbleMode == BubbleMode.FALLBACK_CARD ||
                    bubbleMode == BubbleMode.ERROR_CARD
                if (force || !busy) {
                    hideBubbleTemporarily()
                }
            }
            ACTION_SYNC_STATE -> {
                val phaseName = intent.getStringExtra(EXTRA_PHASE) ?: "IDLE"
                val durMs = intent.getLongExtra(EXTRA_DURATION_MS, 0L)
                handleSyncPhase(phaseName, durMs)
            }
            ACTION_HANDLE_RESULT -> {
                val text = intent.getStringExtra(EXTRA_TRANSCRIPT) ?: ""
                val insertStatus = intent.getStringExtra(EXTRA_INSERT_STATUS) ?: "NO_INPUT_CONNECTION"
                handleResult(text, insertStatus)
            }
            ACTION_HANDLE_ERROR -> {
                val msg = intent.getStringExtra(EXTRA_ERROR_MESSAGE) ?: "Transcription failed."
                handleError(msg)
            }
            ACTION_REFRESH -> {
                if (rootContainer != null && bubbleMode == BubbleMode.OPTIONS_MENU) {
                    renderBubbleContent()
                    clampAndUpdateLayout(snapToEdge = false)
                }
            }
        }
        return START_NOT_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        clampAndUpdateLayout(snapToEdge = bubbleMode == BubbleMode.IDLE)
    }

    private fun handleSyncPhase(phaseName: String, durationMs: Long) {
        if (rootContainer == null) return
        when (phaseName) {
            SvaramRecordingService.Phase.RECORDING.name -> {
                if (bubbleMode != BubbleMode.RECORDING) setMode(BubbleMode.RECORDING)
                recordingWave?.contentDescription = "Pause recording, ${formatDuration(durationMs)}"
            }
            SvaramRecordingService.Phase.PAUSED.name -> {
                if (bubbleMode != BubbleMode.PAUSED) setMode(BubbleMode.PAUSED)
            }
            SvaramRecordingService.Phase.PROCESSING.name -> {
                if (bubbleMode != BubbleMode.PROCESSING) setMode(BubbleMode.PROCESSING)
            }
            SvaramRecordingService.Phase.IDLE.name -> {
                if (bubbleMode == BubbleMode.RECORDING ||
                    bubbleMode == BubbleMode.PAUSED ||
                    bubbleMode == BubbleMode.PROCESSING
                ) {
                    setMode(BubbleMode.IDLE)
                }
            }
        }
    }

    private fun handleResult(transcriptText: String, insertStatus: String) {
        if (rootContainer == null) return
        mainHandler.removeCallbacks(autoResetRunnable)

        if (transcriptText.isBlank()) {
            handleError("No speech was detected. Speak clearly closer to the mic and try again.")
            return
        }

        lastTranscriptText = transcriptText
        lastInsertStatus = insertStatus
        performHaptic()

        if (insertStatus == InsertionOutcome.INSERTED.wireValue || insertStatus == InsertionOutcome.COPIED.wireValue) {
            setMode(BubbleMode.SUCCESS)
            mainHandler.postDelayed(autoResetRunnable, 1300L)
        } else {
            setMode(BubbleMode.FALLBACK_CARD)
        }
    }

    private fun handleError(message: String) {
        if (rootContainer == null) return
        mainHandler.removeCallbacks(autoResetRunnable)
        lastErrorMessage = message
        setMode(BubbleMode.ERROR_CARD)
    }

    private fun showBubble(persistEnabled: Boolean = true) {
        if (!Settings.canDrawOverlays(this)) {
            if (NativeSessionStore.isCopyBubble(this)) releaseCopyBubble(this)
            RecordingEventBus.emit("error", mapOf("code" to "OVERLAY_PERMISSION_DENIED"))
            if (persistEnabled) {
                NativeSessionStore.setFloatingBubbleEnabled(this, false)
            }
            stopSelfResult(lastStartId)
            return
        }

        if (persistEnabled) {
            NativeSessionStore.setFloatingBubbleEnabled(this, true)
        }

        if (rootContainer != null) {
            if (bubbleMode == BubbleMode.IDLE && !touchActive) {
                renderBubbleContent()
                clampAndUpdateLayout(snapToEdge = true)
            }
            RecordingEventBus.emit("overlay_shown")
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val bounds = getUsableBounds()
        val idleSizePx = dp(IDLE_BUBBLE_SIZE_DP)
        val defaultX = bounds.maxX - idleSizePx - dp(12)
        val defaultY = if (currentImeTopY > 0) {
            (bounds.maxY - idleSizePx - dp(12)).coerceAtLeast(bounds.minY)
        } else {
            dp(220)
        }
        val savedX = prefs.getInt(KEY_X, defaultX).coerceIn(bounds.minX, bounds.maxX - idleSizePx)
        val savedY = prefs.getInt(KEY_Y, defaultY).coerceIn(bounds.minY, bounds.maxY - idleSizePx)

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = savedX
            y = savedY
        }

        anchorBubbleX = savedX
        anchorBubbleY = savedY
        hasAnchorBubblePosition = true

        val container = object : FrameLayout(this) {
            private var downX = 0f
            private var downY = 0f
            private var originX = 0
            private var originY = 0
            private var dragging = false
            private var genericDrag = false
            override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
                if (!genericDrag) return false
                if (event.actionMasked == MotionEvent.ACTION_MOVE &&
                    hypot((event.rawX - downX).toDouble(), (event.rawY - downY).toDouble()) >
                    ViewConfiguration.get(context).scaledTouchSlop) {
                    dragging = true
                    return true
                }
                return dragging
            }
            override fun onTouchEvent(event: MotionEvent): Boolean {
                if (!dragging) return super.onTouchEvent(event)
                val params = this@SvaramOverlayService.layoutParams
                if (event.actionMasked == MotionEvent.ACTION_MOVE && params != null) {
                    params.x = originX + (event.rawX - downX).toInt()
                    params.y = originY + (event.rawY - downY).toInt()
                    clampAndUpdateLayout(snapToEdge = false)
                }
                return true
            }

            override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
                if (ev.actionMasked == MotionEvent.ACTION_DOWN) {
                    touchActive = true
                    genericDrag = bubbleMode != BubbleMode.IDLE
                    dragging = false
                    downX = ev.rawX
                    downY = ev.rawY
                    originX = this@SvaramOverlayService.layoutParams?.x ?: 0
                    originY = this@SvaramOverlayService.layoutParams?.y ?: 0
                }
                if (ev.actionMasked == MotionEvent.ACTION_OUTSIDE &&
                    isDismissibleMenuMode(bubbleMode) &&
                    (SystemClock.uptimeMillis() - modeChangedAtMs) > 120L
                ) {
                    setMode(BubbleMode.IDLE)
                    return true
                }
                val handled = super.dispatchTouchEvent(ev)
                if (ev.actionMasked == MotionEvent.ACTION_UP || ev.actionMasked == MotionEvent.ACTION_CANCEL) {
                    touchActive = false
                    if (dragging) {
                        val position = this@SvaramOverlayService.layoutParams
                        if (position != null) {
                            anchorBubbleX = position.x
                            anchorBubbleY = position.y
                            hasAnchorBubblePosition = true
                            getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
                                .putInt(KEY_X, position.x).putInt(KEY_Y, position.y).apply()
                        }
                    }
                    dragging = false
                    deferredMode?.let { deferredMode = null; setMode(it) }
                }
                return handled
            }
        }
        try {
            rootContainer = container
            layoutParams = params
            renderBubbleContent()
            windowManager.addView(container, params)
            clampAndUpdateLayout(snapToEdge = true)
            RecordingEventBus.emit("overlay_shown")
        } catch (e: Exception) {
            if (NativeSessionStore.isCopyBubble(this)) releaseCopyBubble(this)
            rootContainer = null
            layoutParams = null
            recordingWave = null
            statusBadgeDot = null
            RecordingEventBus.emit(
                "error",
                mapOf(
                    "code" to "OVERLAY_ADD_FAILED",
                    "message" to (e.message ?: "Unable to display floating bubble"),
                ),
            )
            stopSelfResult(lastStartId)
        }
    }

    private fun isDismissibleMenuMode(mode: BubbleMode): Boolean {
        return mode == BubbleMode.OPTIONS_MENU ||
            mode == BubbleMode.FALLBACK_CARD ||
            mode == BubbleMode.ERROR_CARD
    }

    private fun setMode(mode: BubbleMode) {
        if (touchActive) { deferredMode = mode; return }
        val previousMode = bubbleMode
        val params = layoutParams
        if (previousMode == BubbleMode.IDLE && mode != BubbleMode.IDLE && params != null) {
            anchorBubbleX = params.x
            anchorBubbleY = params.y
            hasAnchorBubblePosition = true
        }
        if (mode != BubbleMode.IDLE) {
            hideCloseTargetOverlay()
        }
        bubbleMode = mode
        modeChangedAtMs = SystemClock.uptimeMillis()

        if (params != null) {
            params.flags = if (isDismissibleMenuMode(mode)) {
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH
            } else {
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
            }
            if (mode == BubbleMode.IDLE && previousMode != BubbleMode.IDLE && hasAnchorBubblePosition) {
                params.x = anchorBubbleX
                params.y = anchorBubbleY
            }
        }

        renderBubbleContent()
        val returningFromPopup = mode == BubbleMode.IDLE && previousMode != BubbleMode.IDLE
        val shouldSnapEdge = !returningFromPopup && (
            mode == BubbleMode.IDLE ||
                mode == BubbleMode.RECORDING ||
                mode == BubbleMode.PAUSED ||
                mode == BubbleMode.PROCESSING
            )
        clampAndUpdateLayout(snapToEdge = shouldSnapEdge)
    }

    private fun renderBubbleContent() {
        val container = rootContainer ?: return
        container.removeAllViews()
        recordingWave = null
        statusBadgeDot = null

        val content: View = when (bubbleMode) {
            BubbleMode.IDLE -> buildIdleBubbleView()
            BubbleMode.RECORDING, BubbleMode.PAUSED -> buildRecordingPillView(isPaused = bubbleMode == BubbleMode.PAUSED)
            BubbleMode.PROCESSING -> buildProcessingPillView()
            BubbleMode.SUCCESS -> buildSuccessPillView()
            BubbleMode.FALLBACK_CARD -> buildFallbackCardView()
            BubbleMode.ERROR_CARD -> buildErrorCardView()
            BubbleMode.OPTIONS_MENU -> buildOptionsMenuView()
        }
        container.addView(content)
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun buildIdleBubbleView(): View {
        val sizePx = dp(IDLE_BUBBLE_SIZE_DP)
        val wrapper = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(sizePx, sizePx)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1C1919"))
                setStroke(dp(2), Color.parseColor("#CCFFFFFF"))
            }
            elevation = dp(8).toFloat()
            alpha = IDLE_BUBBLE_ALPHA
            contentDescription = "Swaram dictation bubble"
        }

        val icon = ImageView(this).apply {
            setImageResource(R.drawable.ic_swaram_logo)
            val pad = dp(7)
            setPadding(pad, pad, pad, pad)
            layoutParams = FrameLayout.LayoutParams(sizePx, sizePx)
        }
        wrapper.addView(icon)

        val badgeLabel = NativeSessionStore.getCompactOverlayLanguageBadge(this)
        val badgeView = TextView(this).apply {
            text = badgeLabel
            setTextColor(Color.WHITE)
            textSize = 8f
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(4), dp(1), dp(4), dp(1))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(7).toFloat()
                setColor(Color.parseColor("#E618181B"))
                setStroke(dp(1), Color.parseColor("#80FFFFFF"))
            }
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            )
        }
        wrapper.addView(badgeView)

        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop.toFloat()
        var startX = 0
        var startY = 0
        var downRawX = 0f
        var downRawY = 0f
        var moved = false
        var longPressed = false

        val revealCloseRunnable = Runnable {
            if (!longPressed && rootContainer != null && bubbleMode == BubbleMode.IDLE) {
                showCloseTargetOverlay()
            }
        }

        val longPressRunnable = Runnable {
            if (!moved && rootContainer != null && bubbleMode == BubbleMode.IDLE) {
                longPressed = true
                hoveringCloseTarget = false
                hideCloseTargetOverlay()
                performHaptic()
                deferredMode = BubbleMode.OPTIONS_MENU
            }
        }

        wrapper.setOnTouchListener { v, event ->
            val params = layoutParams ?: return@setOnTouchListener false
            val view = rootContainer ?: return@setOnTouchListener false
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    downRawX = event.rawX
                    downRawY = event.rawY
                    moved = false
                    longPressed = false
                    hoveringCloseTarget = false
                    v.animate().scaleX(0.94f).scaleY(0.94f).alpha(1f).setDuration(80).start()
                    mainHandler.removeCallbacks(revealCloseRunnable)
                    mainHandler.removeCallbacks(longPressRunnable)
                    mainHandler.postDelayed(revealCloseRunnable, 220L)
                    mainHandler.postDelayed(longPressRunnable, 700L)
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (!moved && hypot(dx.toDouble(), dy.toDouble()) > touchSlop) {
                        moved = true
                        mainHandler.removeCallbacks(longPressRunnable)
                        mainHandler.removeCallbacks(revealCloseRunnable)
                        v.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(80).start()
                        showCloseTargetOverlay()
                    }
                    if (moved) {
                        val bounds = getUsableBounds()
                        val w = view.width.coerceAtLeast(sizePx)
                        val h = view.height.coerceAtLeast(sizePx)
                        val rawX = (startX + dx.toInt()).coerceIn(
                            bounds.minX,
                            (bounds.maxX - w).coerceAtLeast(bounds.minX),
                        )
                        val rawY = (startY + dy.toInt()).coerceIn(
                            bounds.minY,
                            (bounds.maxY - h).coerceAtLeast(bounds.minY),
                        )
                        val bubbleCenterX = rawX + w / 2f
                        val bubbleCenterY = rawY + h / 2f
                        val hitRadius = dp(72).toFloat()
                        val nowHovering = closeTargetView != null &&
                            isWithinCloseTarget(
                                bubbleCenterX = bubbleCenterX,
                                bubbleCenterY = bubbleCenterY,
                                closeCenterX = closeCenterX,
                                closeCenterY = closeCenterY,
                                hitRadiusPx = hitRadius,
                            )

                        if (nowHovering != hoveringCloseTarget) {
                            hoveringCloseTarget = nowHovering
                            updateCloseTargetHighlight(nowHovering)
                            if (nowHovering) {
                                performHaptic()
                                v.animate().scaleX(0.86f).scaleY(0.86f).alpha(0.88f).setDuration(100).start()
                            } else {
                                v.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(100).start()
                            }
                        }

                        if (nowHovering) {
                            params.x = (closeCenterX - w / 2f).toInt()
                            params.y = (closeCenterY - h / 2f).toInt()
                        } else {
                            params.x = rawX
                            params.y = rawY
                        }
                        windowManager.updateViewLayout(view, params)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    mainHandler.removeCallbacks(revealCloseRunnable)
                    mainHandler.removeCallbacks(longPressRunnable)
                    val dropToClose = moved && hoveringCloseTarget
                    hoveringCloseTarget = false
                    hideCloseTargetOverlay()
                    v.animate().scaleX(1f).scaleY(1f).alpha(IDLE_BUBBLE_ALPHA).setDuration(120).start()
                    if (longPressed) {
                        true
                    } else if (dropToClose) {
                        performHaptic()
                        dismissBubble()
                        true
                    } else if (moved) {
                        clampAndUpdateLayout(snapToEdge = true, persistPosition = true)
                        true
                    } else {
                        performHaptic()
                        if (!PermissionManager.hasMicrophonePermission(this)) {
                            MainActivity.launchForOnTheSpotMic(
                                this,
                                source = SvaramRecordingService.SOURCE_OVERLAY,
                            )
                        } else if (NativeSessionStore.isCopyBubble(this) && Build.VERSION.SDK_INT >= 30) {
                            startActivity(Intent(this, BubbleRecordingActivity::class.java).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                            })
                        } else {
                            SvaramRecordingService.startRecording(
                                this,
                                source = SvaramRecordingService.SOURCE_OVERLAY,
                            )
                        }
                        true
                    }
                }
                MotionEvent.ACTION_CANCEL -> {
                    mainHandler.removeCallbacks(revealCloseRunnable)
                    mainHandler.removeCallbacks(longPressRunnable)
                    hoveringCloseTarget = false
                    hideCloseTargetOverlay()
                    v.animate().scaleX(1f).scaleY(1f).alpha(IDLE_BUBBLE_ALPHA).setDuration(120).start()
                    if (moved) {
                        clampAndUpdateLayout(snapToEdge = true, persistPosition = true)
                    }
                    true
                }
                else -> false
            }
        }

        return wrapper
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun buildRecordingPillView(isPaused: Boolean): View {
        val sizePx = dp(52)
        val gap = dp(5)
        val bounds = getUsableBounds()
        val waveWidth = (bounds.maxX - bounds.minX - 2 * (sizePx + gap)).coerceIn(dp(48), dp(96))
        val wrapper = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            gravity = Gravity.CENTER_VERTICAL
        }
        fun action(icon: Int, label: String, run: () -> Unit) = ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams(sizePx, sizePx)
            contentDescription = label
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.BLACK)
            }
            scaleType = ImageView.ScaleType.CENTER
            setImageResource(icon)
            setOnClickListener {
                if (!wrapper.isEnabled) return@setOnClickListener
                wrapper.isEnabled = false
                performHaptic()
                run()
            }
        }

        wrapper.addView(action(R.drawable.ic_record_cancel, "Discard recording") {
            SvaramRecordingService.cancelRecording(this)
        })
        val wave = RecordingWaveView(this, isPaused).apply {
            layoutParams = LinearLayout.LayoutParams(waveWidth, sizePx).apply {
                setMargins(gap, 0, gap, 0)
            }
            background = GradientDrawable().apply {
                cornerRadius = sizePx / 2f
                setColor(Color.BLACK)
            }
            contentDescription = if (isPaused) "Resume recording" else "Pause recording"
            setOnClickListener {
                if (!wrapper.isEnabled) return@setOnClickListener
                performHaptic()
                if (isPaused) {
                    SvaramRecordingService.resumeRecording(this@SvaramOverlayService)
                } else {
                    SvaramRecordingService.pauseRecording(this@SvaramOverlayService)
                }
            }
        }
        recordingWave = wave
        wrapper.addView(wave)
        wrapper.addView(action(R.drawable.ic_record_confirm, "Finish and transcribe") {
            SvaramRecordingService.stopRecording(this)
        })

        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop.toFloat()
        var startX = 0
        var startY = 0
        var downRawX = 0f
        var downRawY = 0f
        var moved = false

        wave.setOnTouchListener { v, event ->
            val params = layoutParams ?: return@setOnTouchListener false
            val view = rootContainer ?: return@setOnTouchListener false
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    downRawX = event.rawX
                    downRawY = event.rawY
                    moved = false
                    v.animate().scaleX(0.92f).scaleY(0.92f).setDuration(70).start()
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (!moved && hypot(dx.toDouble(), dy.toDouble()) > touchSlop) {
                        moved = true
                        v.animate().scaleX(1f).scaleY(1f).setDuration(70).start()
                    }
                    if (moved) {
                        val bounds = getUsableBounds()
                        val w = view.width.coerceAtLeast(sizePx)
                        val h = view.height.coerceAtLeast(sizePx)
                        params.x = (startX + dx.toInt()).coerceIn(
                            bounds.minX,
                            (bounds.maxX - w).coerceAtLeast(bounds.minX),
                        )
                        params.y = (startY + dy.toInt()).coerceIn(
                            bounds.minY,
                            (bounds.maxY - h).coerceAtLeast(bounds.minY),
                        )
                        windowManager.updateViewLayout(view, params)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    v.animate().scaleX(1f).scaleY(1f).setDuration(70).start()
                    if (moved) {
                        clampAndUpdateLayout(snapToEdge = true, persistPosition = true)
                    } else {
                        v.performClick()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    v.animate().scaleX(1f).scaleY(1f).setDuration(70).start()
                    if (moved) {
                        clampAndUpdateLayout(snapToEdge = true, persistPosition = true)
                    }
                    true
                }
                else -> false
            }
        }

        return wrapper
    }

    private fun buildProcessingPillView(): View {
        val sizePx = dp(56)
        val wrapper = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(sizePx, sizePx)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.BLACK)
            }
            elevation = dp(10).toFloat()
            contentDescription = "Transcribing audio"
        }

        val spinner = ProgressBar(this).apply {
            isIndeterminate = true
            indeterminateTintList = ColorStateList.valueOf(Color.WHITE)
            val spinnerSize = dp(26)
            layoutParams = FrameLayout.LayoutParams(spinnerSize, spinnerSize, Gravity.CENTER)
        }
        wrapper.addView(spinner)
        return wrapper
    }

    private fun buildSuccessPillView(): View {
        return LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(14), dp(10), dp(16), dp(10))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(24).toFloat()
                setColor(Color.parseColor("#113322"))
                setStroke(dp(1), Color.parseColor("#22C55E"))
            }
            elevation = dp(10).toFloat()
            addView(
                TextView(this@SvaramOverlayService).apply {
                    text = if (lastInsertStatus == InsertionOutcome.COPIED.wireValue) "✓ Copied" else "✓ Inserted"
                    setTextColor(Color.parseColor("#86EFAC"))
                    textSize = 13f
                    typeface = Typeface.DEFAULT_BOLD
                },
            )
        }
    }

    private fun buildFallbackCardView(): View {
        val (titleText, reasonText) = when (lastInsertStatus) {
            InsertionOutcome.COPY_FAILED.wireValue -> "Copy failed" to "Tap Copy to try again."
            InsertionOutcome.REVIEW_LANGUAGE.wireValue -> {
                "Review transcript" to "Deepgram detected a language outside your selection. Review the text before copying."
            }
            InsertionOutcome.RESTRICTED_FIELD.wireValue -> {
                "Insertion blocked" to "Direct insertion isn't allowed in protected or uneditable fields."
            }
            InsertionOutcome.TARGET_LOST.wireValue -> {
                "Field focus changed" to "Focus moved away before dictation finished. Tap Copy to paste manually."
            }
            else -> {
                "Direct insertion unavailable" to "This app doesn't support accessibility text insertion. Tap Copy to paste manually."
            }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(dp(296), LinearLayout.LayoutParams.WRAP_CONTENT)
            setPadding(dp(14), dp(12), dp(14), dp(12))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(20).toFloat()
                setColor(Color.parseColor("#181B22"))
                setStroke(dp(1), Color.parseColor("#4697CF"))
            }
            elevation = dp(12).toFloat()
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(
                TextView(this@SvaramOverlayService).apply {
                    text = titleText
                    setTextColor(Color.WHITE)
                    textSize = 13f
                    typeface = Typeface.DEFAULT_BOLD
                    layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
                },
            )
            addView(
                makePillButton("✕", "#2E2E36", Color.WHITE) {
                    setMode(BubbleMode.IDLE)
                    if (SvaramAccessibilityService.isConnected()) {
                        SvaramAccessibilityService.notifyFallbackCardClosed()
                    }
                },
            )
        }
        card.addView(headerRow)

        card.addView(
            TextView(this).apply {
                text = reasonText
                setTextColor(Color.parseColor("#A1A1AA"))
                textSize = 11f
                setPadding(0, dp(4), 0, dp(8))
            },
        )

        card.addView(
            TextView(this).apply {
                text = lastTranscriptText
                setTextColor(Color.WHITE)
                textSize = 14f
                maxLines = 4
                ellipsize = TextUtils.TruncateAt.END
                setPadding(dp(10), dp(8), dp(10), dp(8))
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = dp(12).toFloat()
                    setColor(Color.parseColor("#27272A"))
                }
            },
        )

        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(10), 0, 0)
            addView(
                makePillButton("Copy to paste", "#4697CF", Color.WHITE) {
                    copyToClipboard(lastTranscriptText)
                    setMode(BubbleMode.IDLE)
                    if (SvaramAccessibilityService.isConnected()) {
                        SvaramAccessibilityService.notifyFallbackCardClosed()
                    }
                },
            )
        }
        card.addView(actionsRow)
        return card
    }

    private fun buildErrorCardView(): View {
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(dp(280), LinearLayout.LayoutParams.WRAP_CONTENT)
            setPadding(dp(14), dp(12), dp(14), dp(12))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(20).toFloat()
                setColor(Color.parseColor("#18181B"))
                setStroke(dp(1), Color.parseColor("#EF4444"))
            }
            elevation = dp(12).toFloat()
        }

        card.addView(
            TextView(this).apply {
                text = "Dictation issue"
                setTextColor(Color.parseColor("#FCA5A5"))
                textSize = 13f
                typeface = Typeface.DEFAULT_BOLD
            },
        )
        card.addView(
            TextView(this).apply {
                text = lastErrorMessage
                setTextColor(Color.WHITE)
                textSize = 12f
                setPadding(0, dp(6), 0, dp(10))
            },
        )

        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(
                makePillButton("Open Swaram", "#4697CF", Color.WHITE) {
                    setMode(BubbleMode.IDLE)
                    openSvaramApp()
                },
            )
            addView(
                makePillButton("Dismiss", "#2E2E36", Color.WHITE, marginStart = dp(8)) {
                    setMode(BubbleMode.IDLE)
                },
            )
        }
        card.addView(row)
        return card
    }

    private fun buildOptionsMenuView(): View {
        val snippets = NativeSessionStore.getPinnedSnippets(this)
        val menu = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(dp(236), LinearLayout.LayoutParams.WRAP_CONTENT)
            setPadding(dp(12), dp(12), dp(12), dp(12))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(20).toFloat()
                setColor(Color.parseColor("#18181B"))
                setStroke(dp(1), Color.parseColor("#3F3F46"))
            }
            elevation = dp(12).toFloat()
        }

        val speechSnap = NativeSessionStore.getSpeechPreferencesSnapshot(this)
        val badgeText = NativeSessionStore.getCompactOverlayLanguageBadge(this)
        val styleNote = if (speechSnap.recognitionMode == "fixed" &&
            speechSnap.preferredLanguage != "en" &&
            speechSnap.writingStyle == "romanized"
        ) {
            " · Romanized"
        } else {
            ""
        }
        menu.addView(
            TextView(this).apply {
                text = "Swaram · $badgeText$styleNote"
                setTextColor(Color.parseColor("#A1A1AA"))
                textSize = 11f
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(6), 0, 0, dp(8))
            },
        )

        menu.addView(
            TextView(this).apply {
                text = "Pinned Notes (${snippets.size})"
                setTextColor(Color.parseColor("#71717A"))
                textSize = 10.5f
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(6), dp(2), 0, dp(4))
            },
        )

        if (snippets.isNotEmpty()) {
            val notesContainer = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
            }
            snippets.forEach { snippet ->
                notesContainer.addView(
                    makeMenuRow((if (NativeSessionStore.isCopyBubble(this)) "Copy: " else "Insert: ") + snippet.title) {
                        val outcome = if (NativeSessionStore.isCopyBubble(this)) copyTranscript(this, snippet.body)
                            else SvaramAccessibilityService.insertTextIntoActiveTarget(snippet.body)
                        handleResult(snippet.body, outcome.wireValue)
                    },
                )
            }
            if (snippets.size > 4) {
                menu.addView(
                    ScrollView(this).apply {
                        layoutParams = LinearLayout.LayoutParams(
                            LinearLayout.LayoutParams.MATCH_PARENT,
                            dp(168),
                        )
                        addView(notesContainer)
                    },
                )
            } else {
                menu.addView(notesContainer)
            }
        } else {
            menu.addView(
                makeMenuRow("No pinned notes — Tap to add", Color.parseColor("#A1A1AA")) {
                    setMode(BubbleMode.IDLE)
                    openSvaramApp()
                },
            )
        }

        menu.addView(
            makeMenuRow("Open Swaram") {
                setMode(BubbleMode.IDLE)
                openSvaramApp()
            },
        )
        menu.addView(
            makeMenuRow("Move to opposite side") {
                val params = layoutParams
                if (params != null) {
                    params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                    if (hasAnchorBubblePosition) {
                        params.x = anchorBubbleX
                        params.y = anchorBubbleY
                    }
                }
                bubbleMode = BubbleMode.IDLE
                renderBubbleContent()
                flipBubbleEdge()
            },
        )
        menu.addView(
            makeMenuRow(if (NativeSessionStore.isCopyBubble(this)) "Turn off bubble" else "Hide for now", Color.parseColor("#FCA5A5")) {
                dismissBubble()
            },
        )
        menu.addView(
            makeMenuRow("Cancel", Color.parseColor("#A1A1AA")) {
                setMode(BubbleMode.IDLE)
            },
        )
        return menu
    }

    private fun makeMenuRow(label: String, textColor: Int = Color.WHITE, onClick: () -> Unit): View {
        return TextView(this).apply {
            text = label
            setTextColor(textColor)
            textSize = 13f
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(10), dp(10), dp(10), dp(10))
            setOnClickListener { onClick() }
        }
    }

    private fun makePillButton(
        label: String,
        bgHex: String,
        textColor: Int,
        marginStart: Int = 0,
        onClick: () -> Unit,
    ): TextView {
        return TextView(this).apply {
            text = label
            setTextColor(textColor)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(12), dp(6), dp(12), dp(6))
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                this.marginStart = marginStart
            }
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(18).toFloat()
                setColor(Color.parseColor(bgHex))
            }
            setOnClickListener { onClick() }
        }
    }

    private fun flipBubbleEdge() {
        val params = layoutParams ?: return
        val view = rootContainer ?: return
        val bounds = getUsableBounds()
        view.measure(
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        val width = view.measuredWidth.coerceAtLeast(dp(IDLE_BUBBLE_SIZE_DP))
        val midX = (bounds.minX + bounds.maxX) / 2
        params.x = if (params.x + width / 2 < midX) {
            (bounds.maxX - width).coerceAtLeast(bounds.minX)
        } else {
            bounds.minX
        }
        clampAndUpdateLayout(snapToEdge = false, persistPosition = true)
    }

    private fun clampAndUpdateLayout(snapToEdge: Boolean, persistPosition: Boolean = false) {
        val params = layoutParams ?: return
        val view = rootContainer ?: return
        if (!view.isAttachedToWindow) return

        view.measure(
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
            View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED),
        )
        // Always use fresh measuredWidth/measuredHeight so shrinking from OPTIONS_MENU -> IDLE
        // never clamps against the old menu width.
        val viewW = view.measuredWidth.coerceAtLeast(dp(IDLE_BUBBLE_SIZE_DP))
        val viewH = view.measuredHeight.coerceAtLeast(dp(IDLE_BUBBLE_SIZE_DP))
        val bounds = getUsableBounds()

        val maxX = (bounds.maxX - viewW).coerceAtLeast(bounds.minX)
        val maxY = (bounds.maxY - viewH).coerceAtLeast(bounds.minY)

        if (snapToEdge) {
            val center = params.x + viewW / 2
            val screenCenter = (bounds.minX + bounds.maxX) / 2
            params.x = if (center >= screenCenter) maxX else bounds.minX
        } else {
            params.x = params.x.coerceIn(bounds.minX, maxX)
        }
        params.y = params.y.coerceIn(bounds.minY, maxY)

        val avoid = currentTargetRect
        if (avoid != null && (bubbleMode == BubbleMode.IDLE || bubbleMode == BubbleMode.RECORDING || bubbleMode == BubbleMode.PAUSED || bubbleMode == BubbleMode.PROCESSING)) {
            val bubbleRect = Rect(params.x, params.y, params.x + viewW, params.y + viewH)
            if (Rect.intersects(bubbleRect, avoid)) {
                val aboveY = avoid.top - viewH - dp(8)
                val belowY = avoid.bottom + dp(8)
                when {
                    aboveY >= bounds.minY -> params.y = aboveY.coerceIn(bounds.minY, maxY)
                    belowY <= maxY -> params.y = belowY.coerceIn(bounds.minY, maxY)
                    else -> {
                        val screenMidX = (bounds.minX + bounds.maxX) / 2
                        params.x = if (avoid.centerX() >= screenMidX) bounds.minX else maxX
                    }
                }
            }
        }

        try {
            windowManager.updateViewLayout(view, params)
        } catch (_: Exception) {
        }
        if (bubbleMode == BubbleMode.IDLE && persistPosition) {
            anchorBubbleX = params.x
            anchorBubbleY = params.y
            hasAnchorBubblePosition = true
            savePosition(params.x, params.y)
        }
    }

    private data class ScreenBounds(
        val minX: Int,
        val minY: Int,
        val maxX: Int,
        val maxY: Int,
    )

    private fun getUsableBounds(): ScreenBounds {
        val margin = dp(10)
        val base = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val wmBounds = windowManager.currentWindowMetrics.bounds
            val insets = windowManager.currentWindowMetrics.windowInsets
                .getInsetsIgnoringVisibility(
                    WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
                )
            ScreenBounds(
                minX = insets.left + margin,
                minY = insets.top + margin,
                maxX = wmBounds.width() - insets.right - margin,
                maxY = wmBounds.height() - insets.bottom - margin,
            )
        } else {
            val metrics = resources.displayMetrics
            ScreenBounds(
                minX = margin,
                minY = dp(28),
                maxX = metrics.widthPixels - margin,
                maxY = metrics.heightPixels - dp(48),
            )
        }
        val effectiveMaxY = if (currentImeTopY > 0) {
            minOf(base.maxY, currentImeTopY - margin).coerceAtLeast(base.minY + dp(IDLE_BUBBLE_SIZE_DP))
        } else {
            base.maxY
        }
        return base.copy(maxY = effectiveMaxY)
    }

    private fun copyToClipboard(text: String) {
        val copied = copyTranscript(this, text) == InsertionOutcome.COPIED
        Toast.makeText(this, if (copied) "Copied to clipboard" else "Unable to copy", Toast.LENGTH_SHORT).show()
    }

    private fun openSvaramApp() {
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        startActivity(intent)
    }

    private fun performHaptic() {
        if (!NativeSessionStore.isHapticFeedbackEnabled(this)) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator.vibrate(
                    VibrationEffect.createOneShot(20, VibrationEffect.DEFAULT_AMPLITUDE),
                )
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
                v.vibrate(VibrationEffect.createOneShot(20, VibrationEffect.DEFAULT_AMPLITUDE))
            }
        } catch (_: Exception) {
            // Optional haptic feedback
        }
    }

    private fun savePosition(x: Int, y: Int) {
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_X, x)
            .putInt(KEY_Y, y)
            .apply()
    }

    private fun showCloseTargetOverlay() {
        if (closeTargetView != null) return
        if (!Settings.canDrawOverlays(this)) return

        val bounds = getUsableBounds()
        val circleSize = dp(60)
        val containerSize = dp(76)
        val centerX = (bounds.minX + bounds.maxX) / 2
        val targetY = (bounds.maxY - containerSize - dp(24)).coerceAtLeast(bounds.minY)
        val targetX = centerX - containerSize / 2

        closeCenterX = targetX + containerSize / 2f
        closeCenterY = targetY + containerSize / 2f

        val container = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(containerSize, containerSize)
        }

        val circle = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                circleSize,
                circleSize,
                Gravity.CENTER,
            )
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#D918181B"))
                setStroke(dp(2), Color.parseColor("#E6FFFFFF"))
            }
            elevation = dp(10).toFloat()
        }

        val icon = TextView(this).apply {
            text = "✕"
            setTextColor(Color.WHITE)
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            layoutParams = FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            )
        }
        circle.addView(icon)
        container.addView(circle)

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            containerSize,
            containerSize,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = targetX
            y = targetY
        }

        closeTargetView = container
        closeTargetCircle = circle
        closeTargetIcon = icon
        closeTargetParams = params

        container.alpha = 0f
        circle.translationY = dp(20).toFloat()
        try {
            windowManager.addView(container, params)
            container.animate().alpha(1f).setDuration(140).start()
            circle.animate().translationY(0f).setDuration(160).start()
        } catch (_: Exception) {
            closeTargetView = null
            closeTargetCircle = null
            closeTargetIcon = null
            closeTargetParams = null
        }
    }

    private fun updateCloseTargetHighlight(active: Boolean) {
        val circle = closeTargetCircle ?: return
        val icon = closeTargetIcon
        circle.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(
                Color.parseColor(if (active) "#E6DC2626" else "#D918181B"),
            )
            setStroke(
                dp(2),
                Color.parseColor(if (active) "#FFFFFF" else "#E6FFFFFF"),
            )
        }
        icon?.setTextColor(Color.WHITE)
        circle.animate()
            .scaleX(if (active) 1.18f else 1.0f)
            .scaleY(if (active) 1.18f else 1.0f)
            .setDuration(110)
            .start()
    }

    private fun hideCloseTargetOverlay() {
        val view = closeTargetView
        closeTargetView = null
        closeTargetCircle = null
        closeTargetIcon = null
        closeTargetParams = null
        if (view != null && view.isAttachedToWindow) {
            try {
                windowManager.removeViewImmediate(view)
            } catch (_: Exception) {
                // Ignore if already detached
            }
        }
    }

    private fun dismissBubble() {
        if (NativeSessionStore.isCopyBubble(this)) releaseCopyBubble(this)
        hideBubbleTemporarily()
    }

    private fun hideBubbleAndStop() {
        if (NativeSessionStore.isCopyBubble(this)) releaseCopyBubble(this)
        mainHandler.removeCallbacksAndMessages(null)
        NativeSessionStore.setFloatingBubbleEnabled(this, false)
        hideCloseTargetOverlay()
        removeBubbleView()
        RecordingEventBus.emit("overlay_disabled")
        stopSelfResult(lastStartId)
    }

    private fun hideBubbleTemporarily() {
        mainHandler.removeCallbacksAndMessages(null)
        hideCloseTargetOverlay()
        removeBubbleView()
        RecordingEventBus.emit("overlay_temporarily_hidden")
        stopSelfResult(lastStartId)
    }

    private fun removeBubbleView() {
        val view: View? = rootContainer
        if (view != null && view.isAttachedToWindow) {
            try {
                windowManager.removeViewImmediate(view)
            } catch (_: Exception) {
            }
        }
        rootContainer = null
        layoutParams = null
        recordingWave = null
        statusBadgeDot = null
    }

    override fun onDestroy() {
        SvaramRecordingService.removeListener(recordingStatusListener)
        mainHandler.removeCallbacksAndMessages(null)
        hideCloseTargetOverlay()
        removeBubbleView()
        super.onDestroy()
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun formatDuration(ms: Long): String {
        val sec = (ms / 1000L).toInt()
        val m = sec / 60
        val s = sec % 60
        return String.format("%02d:%02d", m, s)
    }

    companion object {
        fun copyTranscript(context: Context, text: String): InsertionOutcome {
            if (text.isBlank()) return InsertionOutcome.EMPTY_TEXT
            return try {
                val clip = ClipData.newPlainText("Swaram Transcript", text)
                val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                clipboard.setPrimaryClip(clip)
                InsertionOutcome.COPIED
            } catch (_: RuntimeException) {
                InsertionOutcome.COPY_FAILED
            }
        }

        // Keep the non-recording overlay bound only while the user wants it visible.
        private var copyBinding: android.content.ServiceConnection? = null

        fun enableCopyBubble(context: Context) {
            val app = context.applicationContext
            if (copyBinding == null) {
                val connection = object : android.content.ServiceConnection {
                    override fun onServiceConnected(name: android.content.ComponentName, service: IBinder) {}
                    override fun onServiceDisconnected(name: android.content.ComponentName) {}
                }
                check(app.bindService(Intent(app, SvaramOverlayService::class.java), connection, Context.BIND_AUTO_CREATE))
                copyBinding = connection
            }
            NativeSessionStore.setCopyBubble(app, true)
            show(app)
        }

        fun releaseCopyBubble(context: Context) {
            NativeSessionStore.setCopyBubble(context, false)
            copyBinding?.let { context.applicationContext.unbindService(it) }
            copyBinding = null
            RecordingEventBus.emit("copy_bubble_disabled")
        }

        const val ACTION_SHOW = "com.svaram.app.overlay.SHOW"
        const val ACTION_SHOW_FOR_INPUT = "com.svaram.app.overlay.SHOW_FOR_INPUT"
        const val ACTION_HIDE = "com.svaram.app.overlay.HIDE"
        const val ACTION_HIDE_AUTOMATIC = "com.svaram.app.overlay.HIDE_AUTOMATIC"
        const val ACTION_SYNC_STATE = "com.svaram.app.overlay.SYNC_STATE"
        const val ACTION_HANDLE_RESULT = "com.svaram.app.overlay.HANDLE_RESULT"
        const val ACTION_HANDLE_ERROR = "com.svaram.app.overlay.HANDLE_ERROR"
        const val ACTION_REFRESH = "com.svaram.app.overlay.REFRESH"

        const val EXTRA_PHASE = "phase"
        const val EXTRA_DURATION_MS = "durationMs"
        const val EXTRA_TRANSCRIPT = "transcript"
        const val EXTRA_INSERT_STATUS = "insertStatus"
        const val EXTRA_LANGUAGE = "language"
        const val EXTRA_ERROR_CODE = "errorCode"
        const val EXTRA_ERROR_MESSAGE = "errorMessage"
        const val EXTRA_IME_TOP_Y = "imeTopY"
        const val EXTRA_TARGET_LEFT = "targetLeft"
        const val EXTRA_TARGET_TOP = "targetTop"
        const val EXTRA_TARGET_RIGHT = "targetRight"
        const val EXTRA_TARGET_BOTTOM = "targetBottom"
        const val EXTRA_FORCE_HIDE = "forceHide"

        private const val PREFS_NAME = "svaram_overlay_prefs"
        private const val KEY_X = "bubble_x"
        private const val KEY_Y = "bubble_y"
        internal const val IDLE_BUBBLE_SIZE_DP = 46
        internal const val IDLE_BUBBLE_ALPHA = 0.72f

        fun isWithinCloseTarget(
            bubbleCenterX: Float,
            bubbleCenterY: Float,
            closeCenterX: Float,
            closeCenterY: Float,
            hitRadiusPx: Float,
        ): Boolean {
            val dist = hypot(
                (bubbleCenterX - closeCenterX).toDouble(),
                (bubbleCenterY - closeCenterY).toDouble(),
            )
            return dist <= hitRadiusPx
        }

        fun show(context: Context) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply { action = ACTION_SHOW },
            )
        }

        fun showForInput(
            context: Context,
            imeTopY: Int,
            targetLeft: Int,
            targetTop: Int,
            targetRight: Int,
            targetBottom: Int,
        ) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply {
                    action = ACTION_SHOW_FOR_INPUT
                    putExtra(EXTRA_IME_TOP_Y, imeTopY)
                    putExtra(EXTRA_TARGET_LEFT, targetLeft)
                    putExtra(EXTRA_TARGET_TOP, targetTop)
                    putExtra(EXTRA_TARGET_RIGHT, targetRight)
                    putExtra(EXTRA_TARGET_BOTTOM, targetBottom)
                },
            )
        }

        fun refreshIfActive(context: Context) {
            if (!NativeSessionStore.isFloatingBubbleEnabled(context)) return
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply { action = ACTION_REFRESH },
            )
        }

        fun hide(context: Context) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply { action = ACTION_HIDE },
            )
        }

        fun hideAutomatic(context: Context, force: Boolean = false) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply {
                    action = ACTION_HIDE_AUTOMATIC
                    putExtra(EXTRA_FORCE_HIDE, force)
                },
            )
        }

        fun syncState(context: Context, phase: String, durationMs: Long) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply {
                    action = ACTION_SYNC_STATE
                    putExtra(EXTRA_PHASE, phase)
                    putExtra(EXTRA_DURATION_MS, durationMs)
                },
            )
        }

        fun deliverResult(
            context: Context,
            transcript: String,
            insertStatus: String,
            language: String?,
        ) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply {
                    action = ACTION_HANDLE_RESULT
                    putExtra(EXTRA_TRANSCRIPT, transcript)
                    putExtra(EXTRA_INSERT_STATUS, insertStatus)
                    putExtra(EXTRA_LANGUAGE, language)
                },
            )
        }

        fun deliverError(context: Context, errorCode: String, errorMessage: String) {
            context.startService(
                Intent(context, SvaramOverlayService::class.java).apply {
                    action = ACTION_HANDLE_ERROR
                    putExtra(EXTRA_ERROR_CODE, errorCode)
                    putExtra(EXTRA_ERROR_MESSAGE, errorMessage)
                },
            )
        }
    }
}
