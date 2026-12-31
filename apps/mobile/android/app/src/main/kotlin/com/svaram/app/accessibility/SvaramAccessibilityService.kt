package com.svaram.app.accessibility

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Point
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.overlay.SvaramOverlayService
import com.svaram.app.permissions.OverlayPermissionManager
import com.svaram.app.service.SvaramRecordingService

/**
 * System-wide Android AccessibilityService powering Swaram's automatic input-field
 * detection, keyboard visibility tracking, and direct accessibility text insertion
 * without modifying or replacing the user's existing keyboard.
 */
class SvaramAccessibilityService : AccessibilityService() {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val stateMachine = AssistantStateMachine()

    @Volatile
    private var currentFocusedNode: AccessibilityNodeInfo? = null

    @Volatile
    private var lastEventInputNode: AccessibilityNodeInfo? = null

    @Volatile
    private var lastEventInputTimeMs: Long = 0L

    @Volatile
    private var lastEventInputPkg: String? = null

    @Volatile
    private var recordingTargetSession: InputTargetMetadata? = null

    private var screenOffReceiverRegistered = false
    private var isDestroyed = false
    private var paymentVisible = false
    private var disabling = false
    private var urgentEvalPending = false
    private var contentEvalPending = false

    private val urgentEvaluateRunnable = Runnable {
        urgentEvalPending = false
        evaluateActiveContext()
    }

    private val contentEvaluateRunnable = Runnable {
        contentEvalPending = false
        evaluateActiveContext()
    }

    // One-shot settle re-check when IME / WebView resize animations complete cleanly without polling.
    private val settleEvaluateRunnable = Runnable {
        if (!isDestroyed && stateMachine.currentState != AssistantState.READY) {
            evaluateActiveContext()
        }
    }

    private val resetAfterSuccessRunnable = Runnable {
        if (isDestroyed) return@Runnable
        val autoEnabled = NativeSessionStore.isFloatingBubbleEnabled(this)
        val transition = stateMachine.onResultSettled(autoEnabled)
        emitStateChanged()
        applyOverlayTransition(transition)
    }

    private val screenOffReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == Intent.ACTION_SCREEN_OFF) {
                handleScreenOff()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isDestroyed = false
        disabling = false
        paymentVisible = false
        activeInstance = this
        if (NativeSessionStore.isCopyBubble(this)) {
            disabling = true
            disableSelf()
            return
        }
        NativeSessionStore.ensureDefaultAutoBubbleIfUnset(this)

        if (!screenOffReceiverRegistered) {
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(screenOffReceiver, filter, RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                registerReceiver(screenOffReceiver, filter)
            }
            screenOffReceiverRegistered = true
        }

        evaluateActiveContext()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (isDestroyed || disabling || event == null) return
        val pkg = event.packageName?.toString()
        if (InputTargetInspector.isPaymentApp(pkg)) {
            suspendForPayment()
            return
        }
        if (paymentVisible) {
            scheduleUrgentEvaluation()
            return
        }
        // Never react to Swaram's own UI/overlay windows as input targets.
        if (pkg == packageName) return

        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_FOCUSED,
            AccessibilityEvent.TYPE_VIEW_CLICKED,
            AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED -> {
                captureEventSourceCandidate(event, pkg)
                scheduleUrgentEvaluation()
            }
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,
            AccessibilityEvent.TYPE_WINDOWS_CHANGED -> {
                scheduleUrgentEvaluation()
            }
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> {
                scheduleContentEvaluation()
            }
        }
    }

    override fun onInterrupt() {
        handleScreenOff()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        teardownService()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        teardownService()
        super.onDestroy()
    }

    private fun teardownService() {
        isDestroyed = true
        urgentEvalPending = false
        contentEvalPending = false
        mainHandler.removeCallbacksAndMessages(null)
        if (screenOffReceiverRegistered) {
            try {
                unregisterReceiver(screenOffReceiver)
            } catch (_: Exception) {
            }
            screenOffReceiverRegistered = false
        }
        clearFocusedNode()
        clearEventInputNode()
        recordingTargetSession = null
        if (activeInstance === this) {
            activeInstance = null
        }
        if (!NativeSessionStore.isCopyBubble(this)) stopService(Intent(this, SvaramOverlayService::class.java))
    }

    /**
     * Captures event.source (or immediate editable ancestor) on focus/click/selection events
     * so Chrome omnibox, WebView inputs, and Jetpack Compose fields are never missed when
     * AccessibilityNodeInfo.findFocus(FOCUS_INPUT) returns null.
     */
    private fun captureEventSourceCandidate(event: AccessibilityEvent, pkg: String?) {
        val source = try {
            event.source
        } catch (_: Exception) {
            null
        } ?: return

        var cursor: AccessibilityNodeInfo? = source
        var depth = 0
        while (cursor != null && depth <= 3) {
            val (reason, _) = InputTargetInspector.inspectNode(cursor, packageName)
            if (reason == TargetEligibilityReason.ELIGIBLE) {
                replaceEventInputNode(cursor, pkg)
                if (cursor !== source) safeRecycle(source, keep = cursor)
                return
            }
            val nextParent = try {
                cursor.parent
            } catch (_: Exception) {
                null
            }
            if (cursor !== source) {
                safeRecycle(cursor, keep = null)
            }
            cursor = nextParent
            depth++
        }
        if (cursor != null && cursor !== source) {
            safeRecycle(cursor, keep = null)
        }
        safeRecycle(source, keep = null)
    }

    private fun scheduleUrgentEvaluation() {
        // High-priority focus/window events run rapidly and are never starved by content changes.
        if (contentEvalPending) {
            contentEvalPending = false
            mainHandler.removeCallbacks(contentEvaluateRunnable)
        }
        if (!urgentEvalPending) {
            urgentEvalPending = true
            mainHandler.postDelayed(urgentEvaluateRunnable, 30L)
        }
        // Schedule one-shot post-animation settle check for slower IME / WebView resize frames.
        mainHandler.removeCallbacks(settleEvaluateRunnable)
        mainHandler.postDelayed(settleEvaluateRunnable, 260L)
    }

    private fun scheduleContentEvaluation() {
        // Never postpone an already-pending evaluation; otherwise live cursors/animations starve eval.
        if (urgentEvalPending || contentEvalPending) return
        contentEvalPending = true
        mainHandler.postDelayed(contentEvaluateRunnable, 110L)
    }

    private fun handleScreenOff() {
        urgentEvalPending = false
        contentEvalPending = false
        mainHandler.removeCallbacksAndMessages(null)
        recordingTargetSession = null
        SvaramRecordingService.cancelActiveRecording(this)
        stateMachine.onScreenOff()
        clearFocusedNode()
        clearEventInputNode()
        stopService(Intent(this, SvaramOverlayService::class.java))
        emitStateChanged()
    }

    private fun suspendForPayment() {
        if (paymentVisible) return
        paymentVisible = true
        handleScreenOff()
    }

    private fun paymentWindowActive(): Boolean {
        val root = runCatching { rootInActiveWindow }.getOrNull()
        val pkg = root?.packageName?.toString()
        safeRecycle(root, keep = null)
        if (InputTargetInspector.isPaymentApp(pkg)) {
            suspendForPayment()
        } else if (paymentVisible && !pkg.isNullOrBlank() && pkg != "com.android.systemui") {
            // Keyboard or overlay events alone must not unlock a protected target.
            val app = runCatching { windows.firstOrNull {
                it.type == AccessibilityWindowInfo.TYPE_APPLICATION && (it.isActive || it.isFocused)
            }?.root }.getOrNull()
            val foreground = app?.packageName?.toString()
            safeRecycle(app, keep = null)
            if (foreground == pkg) paymentVisible = false
        }
        return paymentVisible
    }

    private fun evaluateActiveContext() {
        if (isDestroyed || disabling || paymentWindowActive()) return

        val (imeVisible, imeTopY) = detectInputMethodWindow()
        val resolved = resolveFocusedInputNode(imeVisible = imeVisible)
        val eligibleMeta = resolved?.first
        val focusedNode = resolved?.second

        replaceFocusedNode(focusedNode)

        val autoBubbleEnabled = NativeSessionStore.isFloatingBubbleEnabled(this)
        val transition = stateMachine.onContextChanged(
            autoBubbleEnabled = autoBubbleEnabled,
            target = eligibleMeta,
            keyboardVisible = imeVisible,
            imeTopY = imeTopY,
        )

        if (transition.previous != transition.current ||
            transition.current == AssistantState.READY
        ) {
            emitStateChanged()
        }
        applyOverlayTransition(transition)
    }

    private fun applyOverlayTransition(transition: AssistantStateMachine.Transition) {
        if (paymentVisible || disabling) return
        if (!OverlayPermissionManager.hasOverlayPermission(this)) {
            if (transition.shouldHideBubble) {
                SvaramOverlayService.hideAutomatic(this)
            }
            return
        }

        if (transition.shouldShowBubble) {
            val target = stateMachine.activeTarget
            SvaramOverlayService.showForInput(
                context = this,
                imeTopY = stateMachine.imeTopY,
                targetLeft = target?.boundsLeft ?: -1,
                targetTop = target?.boundsTop ?: -1,
                targetRight = target?.boundsRight ?: -1,
                targetBottom = target?.boundsBottom ?: -1,
            )
        } else if (transition.shouldHideBubble) {
            SvaramOverlayService.hideAutomatic(this)
        }
    }

    private fun realScreenSizePx(): Pair<Int, Int> {
        val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        if (wm != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val b = wm.maximumWindowMetrics.bounds
            return b.width() to b.height()
        }
        if (wm != null) {
            val pt = Point()
            @Suppress("DEPRECATION")
            wm.defaultDisplay?.getRealSize(pt)
            if (pt.x > 0 && pt.y > 0) return pt.x to pt.y
        }
        val dm = resources.displayMetrics
        return dm.widthPixels to (dm.heightPixels + (96 * dm.density).toInt())
    }

    /**
     * Inspects system AccessibilityWindowInfo entries for an active TYPE_INPUT_METHOD
     * window using physical screen coordinates rather than polling or fixed keyboard heights.
     */
    private fun detectInputMethodWindow(): Pair<Boolean, Int> {
        val currentWindows = try {
            windows
        } catch (_: Exception) {
            null
        } ?: return false to 0

        val minImeHeightPx = (40 * resources.displayMetrics.density).toInt()
        val (screenW, screenH) = realScreenSizePx()
        val imeBounds = Rect()

        var bestDockedTopY = Int.MAX_VALUE
        var found = false

        for (win in currentWindows) {
            if (win.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD) {
                win.getBoundsInScreen(imeBounds)
                val (visible, effectiveTopY) = InputTargetInspector.evaluateImeWindowBounds(
                    imeLeft = imeBounds.left,
                    imeTop = imeBounds.top,
                    imeRight = imeBounds.right,
                    imeBottom = imeBounds.bottom,
                    realScreenWidthPx = screenW,
                    realScreenHeightPx = screenH,
                    minImeHeightPx = minImeHeightPx,
                )
                if (visible) {
                    found = true
                    if (effectiveTopY in 1 until bestDockedTopY) {
                        bestDockedTopY = effectiveTopY
                    }
                }
            }
        }

        val finalTopY = if (bestDockedTopY == Int.MAX_VALUE) 0 else bestDockedTopY
        return if (found) (true to finalTopY) else (false to 0)
    }

    private fun resolveFocusedInputNode(
        imeVisible: Boolean,
    ): Pair<InputTargetMetadata, AccessibilityNodeInfo>? {
        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        }
        val activeAppPackage = root?.packageName?.toString()?.takeIf { it != packageName }

        val focusedFromRoot = try {
            root?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        } catch (_: Exception) {
            null
        }

        if (focusedFromRoot != null) {
            val (reason, meta) = InputTargetInspector.inspectNode(focusedFromRoot, packageName)
            if (reason == TargetEligibilityReason.ELIGIBLE && meta != null) {
                safeRecycle(root, keep = focusedFromRoot)
                return meta to focusedFromRoot
            }
            safeRecycle(focusedFromRoot, keep = null)
        }

        // Check active/focused application windows first (handles Chrome, dialogs, WebViews, split-screen).
        val currentWindows = try {
            windows
        } catch (_: Exception) {
            null
        }
        var fallbackWindowPkg = activeAppPackage
        if (currentWindows != null) {
            val ordered = currentWindows
                .filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }
                .sortedByDescending { (if (it.isActive) 2 else 0) + (if (it.isFocused) 1 else 0) }

            for (win in ordered) {
                val winRoot = try {
                    win.root
                } catch (_: Exception) {
                    null
                } ?: continue
                val winPkg = winRoot.packageName?.toString()
                if (fallbackWindowPkg == null && winPkg != null && winPkg != packageName) {
                    fallbackWindowPkg = winPkg
                }
                if (winPkg == packageName || InputTargetInspector.isPaymentApp(winPkg)) {
                    safeRecycle(winRoot, keep = null)
                    continue
                }
                val candidate = try {
                    winRoot.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                } catch (_: Exception) {
                    null
                }
                if (candidate != null) {
                    val (reason, meta) = InputTargetInspector.inspectNode(candidate, packageName)
                    if (reason == TargetEligibilityReason.ELIGIBLE && meta != null) {
                        safeRecycle(winRoot, keep = candidate)
                        safeRecycle(root, keep = null)
                        return meta to candidate
                    }
                    safeRecycle(candidate, keep = null)
                }
                safeRecycle(winRoot, keep = null)
            }
        }

        safeRecycle(root, keep = null)

        // Fallback to the recently focused/clicked source node when OEM/WebView omits FOCUS_INPUT.
        val cached = lastEventInputNode
        val recentlyClicked = (SystemClock.uptimeMillis() - lastEventInputTimeMs) <= 2500L
        if (cached != null) {
            val refreshed = try {
                cached.refresh()
            } catch (_: Exception) {
                false
            }
            if (refreshed) {
                val (reason, meta) = InputTargetInspector.inspectNode(cached, packageName)
                val sameActiveApp = fallbackWindowPkg == null ||
                    meta?.packageName == fallbackWindowPkg ||
                    lastEventInputPkg == fallbackWindowPkg
                val holdsLiveFocus = meta != null && (cached.isFocused || (imeVisible && recentlyClicked))
                if (reason == TargetEligibilityReason.ELIGIBLE && meta != null && sameActiveApp && holdsLiveFocus) {
                    return meta to cloneNode(cached)
                }
            }
        }

        return null
    }

    @Suppress("DEPRECATION")
    private fun cloneNode(node: AccessibilityNodeInfo): AccessibilityNodeInfo {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            AccessibilityNodeInfo(node)
        } else {
            AccessibilityNodeInfo.obtain(node)
        }
    }

    @Suppress("DEPRECATION")
    private fun safeRecycle(node: AccessibilityNodeInfo?, keep: AccessibilityNodeInfo?) {
        if (node == null || node === keep) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try {
                node.recycle()
            } catch (_: Exception) {
            }
        }
    }

    @Synchronized
    private fun replaceFocusedNode(next: AccessibilityNodeInfo?) {
        val old = currentFocusedNode
        currentFocusedNode = next
        if (old != null && old !== next) {
            safeRecycle(old, keep = next)
        }
    }

    @Synchronized
    private fun clearFocusedNode() {
        val old = currentFocusedNode
        currentFocusedNode = null
        if (old != null) {
            safeRecycle(old, keep = null)
        }
    }

    @Synchronized
    private fun replaceEventInputNode(next: AccessibilityNodeInfo, pkg: String?) {
        val old = lastEventInputNode
        lastEventInputNode = next
        lastEventInputPkg = pkg
        lastEventInputTimeMs = SystemClock.uptimeMillis()
        if (old != null && old !== next) {
            safeRecycle(old, keep = next)
        }
    }

    @Synchronized
    private fun clearEventInputNode() {
        val old = lastEventInputNode
        lastEventInputNode = null
        lastEventInputPkg = null
        lastEventInputTimeMs = 0L
        if (old != null) {
            safeRecycle(old, keep = null)
        }
    }

    private fun emitStateChanged() {
        RecordingEventBus.emit(
            "assistant_state",
            mapOf(
                "state" to stateMachine.currentState.wireValue,
                "keyboardVisible" to stateMachine.keyboardVisible,
                "hasTarget" to (stateMachine.activeTarget != null),
                "targetPackage" to stateMachine.activeTarget?.packageName,
            ),
        )
    }

    fun captureTargetSessionForRecording() {
        if (disabling || paymentWindowActive()) return
        mainHandler.removeCallbacks(resetAfterSuccessRunnable)
        val live = resolveFocusedInputNode(imeVisible = stateMachine.keyboardVisible)
        if (live != null) {
            recordingTargetSession = live.first
            replaceFocusedNode(live.second)
        } else {
            recordingTargetSession = stateMachine.activeTarget
        }
        stateMachine.onRecordingStarted()
        emitStateChanged()
    }

    fun notifyRecordingCancelled() {
        recordingTargetSession = null
        if (paymentVisible || disabling) return
        val autoEnabled = NativeSessionStore.isFloatingBubbleEnabled(this)
        val next = stateMachine.onRecordingCancelled(autoEnabled)
        emitStateChanged()
        if (next != AssistantState.READY) {
            SvaramOverlayService.hideAutomatic(this)
        }
    }

    fun notifyProcessingStarted() {
        stateMachine.onProcessingStarted()
        emitStateChanged()
    }

    /**
     * Re-validates the active input target against the session captured when dictation began
     * and inserts text directly into the focused node using AccessibilityNodeInfo.ACTION_SET_TEXT.
     */
    fun performDirectTextInsertion(dictatedText: String): InsertionOutcome {
        if (isDestroyed || disabling || paymentWindowActive()) return InsertionOutcome.RESTRICTED_FIELD
        if (dictatedText.trim().isEmpty()) {
            stateMachine.onInsertionFailed()
            emitStateChanged()
            return InsertionOutcome.EMPTY_TEXT
        }

        stateMachine.onInsertionStarted()
        emitStateChanged()

        val expectedSession = recordingTargetSession ?: stateMachine.activeTarget
        recordingTargetSession = null

        val liveResolved = resolveFocusedInputNode(imeVisible = true)
        val candidateNode = liveResolved?.second ?: currentFocusedNode
        if (liveResolved != null) {
            replaceFocusedNode(liveResolved.second)
        }

        val outcome = AccessibilityTextInserter.insertIntoNode(
            node = candidateNode,
            expectedSession = expectedSession,
            ownPackageName = packageName,
            dictatedText = dictatedText,
        )

        if (outcome == InsertionOutcome.INSERTED) {
            stateMachine.onInsertionSucceeded()
            emitStateChanged()
            mainHandler.removeCallbacks(resetAfterSuccessRunnable)
            mainHandler.postDelayed(resetAfterSuccessRunnable, 1500L)
        } else {
            stateMachine.onInsertionFailed()
            emitStateChanged()
        }

        return outcome
    }

    fun onFallbackCardClosed() {
        val autoEnabled = NativeSessionStore.isFloatingBubbleEnabled(this)
        val transition = stateMachine.onResultSettled(autoEnabled)
        emitStateChanged()
        applyOverlayTransition(transition)
    }

    companion object {
        @Volatile
        private var activeInstance: SvaramAccessibilityService? = null

        fun isConnected(): Boolean = activeInstance != null

        fun overlayBlocked() = activeInstance?.let { it.paymentVisible || it.disabling } == true

        fun turnOff(): Boolean {
            val service = activeInstance ?: return false
            service.disabling = true
            service.handleScreenOff()
            service.disableSelf()
            return true
        }

        fun currentStateWireValue(): String =
            activeInstance?.stateMachine?.currentState?.wireValue ?: AssistantState.HIDDEN.wireValue

        fun onRecordingStartedFromOverlayOrApp() {
            activeInstance?.captureTargetSessionForRecording()
        }

        fun onRecordingCancelled() {
            activeInstance?.notifyRecordingCancelled()
        }

        fun onProcessingStarted() {
            activeInstance?.notifyProcessingStarted()
        }

        fun insertTextIntoActiveTarget(text: String): InsertionOutcome {
            val svc = activeInstance ?: return InsertionOutcome.TARGET_LOST
            if (NativeSessionStore.isCopyBubble(svc)) return InsertionOutcome.RESTRICTED_FIELD
            return svc.performDirectTextInsertion(text)
        }

        fun notifyFallbackCardClosed() {
            activeInstance?.onFallbackCardClosed()
        }

        fun recheckContext() {
            activeInstance?.let { svc ->
                svc.mainHandler.post {
                    svc.evaluateActiveContext()
                }
            }
        }
    }
}
