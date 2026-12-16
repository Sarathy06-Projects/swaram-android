package com.svaram.app.accessibility

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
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
    private var recordingTargetSession: InputTargetMetadata? = null

    private var screenOffReceiverRegistered = false
    private var isDestroyed = false

    private val evaluateRunnable = Runnable {
        evaluateActiveContext()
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
        activeInstance = this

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
        if (isDestroyed || event == null) return
        val pkg = event.packageName?.toString()
        // Never react to Swaram's own UI/overlay windows as input targets.
        if (pkg == packageName) return

        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_FOCUSED,
            AccessibilityEvent.TYPE_VIEW_CLICKED,
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED,
            AccessibilityEvent.TYPE_WINDOWS_CHANGED -> {
                scheduleEvaluation(delayMs = 70L)
            }
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> {
                scheduleEvaluation(delayMs = 130L)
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
        mainHandler.removeCallbacksAndMessages(null)
        if (screenOffReceiverRegistered) {
            try {
                unregisterReceiver(screenOffReceiver)
            } catch (_: Exception) {
            }
            screenOffReceiverRegistered = false
        }
        clearFocusedNode()
        recordingTargetSession = null
        if (activeInstance === this) {
            activeInstance = null
        }
        SvaramOverlayService.hideAutomatic(this, force = true)
    }

    private fun scheduleEvaluation(delayMs: Long) {
        mainHandler.removeCallbacks(evaluateRunnable)
        mainHandler.postDelayed(evaluateRunnable, delayMs)
    }

    private fun handleScreenOff() {
        mainHandler.removeCallbacks(evaluateRunnable)
        mainHandler.removeCallbacks(resetAfterSuccessRunnable)
        recordingTargetSession = null
        SvaramRecordingService.cancelActiveRecording(this)
        stateMachine.onScreenOff()
        clearFocusedNode()
        SvaramOverlayService.hideAutomatic(this, force = true)
        emitStateChanged()
    }

    private fun evaluateActiveContext() {
        if (isDestroyed) return

        val (imeVisible, imeTopY) = detectInputMethodWindow()
        val resolved = resolveFocusedInputNode()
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

    /**
     * Inspects system AccessibilityWindowInfo entries for an active TYPE_INPUT_METHOD
     * window rather than relying on polling or hardcoded pixel heuristics.
     */
    private fun detectInputMethodWindow(): Pair<Boolean, Int> {
        val currentWindows = try {
            windows
        } catch (_: Exception) {
            null
        } ?: return false to 0

        val minImeHeightPx = (48 * resources.displayMetrics.density).toInt()
        val screenHeightPx = resources.displayMetrics.heightPixels
        val imeBounds = Rect()

        var bestTopY = Int.MAX_VALUE
        var found = false

        for (win in currentWindows) {
            if (win.type == AccessibilityWindowInfo.TYPE_INPUT_METHOD) {
                win.getBoundsInScreen(imeBounds)
                if (imeBounds.height() >= minImeHeightPx &&
                    imeBounds.top in 1 until screenHeightPx
                ) {
                    found = true
                    if (imeBounds.top < bestTopY) {
                        bestTopY = imeBounds.top
                    }
                }
            }
        }

        return if (found) (true to bestTopY) else (false to 0)
    }

    private fun resolveFocusedInputNode(): Pair<InputTargetMetadata, AccessibilityNodeInfo>? {
        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        }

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

        // Some WebViews and multi-window hosts expose FOCUS_INPUT only via windows list.
        val currentWindows = try {
            windows
        } catch (_: Exception) {
            null
        }
        if (currentWindows != null) {
            for (win in currentWindows) {
                if (win.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
                val winRoot = try {
                    win.root
                } catch (_: Exception) {
                    null
                } ?: continue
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
        return null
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
        mainHandler.removeCallbacks(resetAfterSuccessRunnable)
        val live = resolveFocusedInputNode()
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
        val autoEnabled = NativeSessionStore.isFloatingBubbleEnabled(this)
        val next = stateMachine.onRecordingCancelled(autoEnabled)
        emitStateChanged()
        if (next == AssistantState.HIDDEN) {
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
        if (dictatedText.trim().isEmpty()) {
            stateMachine.onInsertionFailed()
            emitStateChanged()
            return InsertionOutcome.EMPTY_TEXT
        }

        stateMachine.onInsertionStarted()
        emitStateChanged()

        val expectedSession = recordingTargetSession ?: stateMachine.activeTarget
        recordingTargetSession = null

        val liveResolved = resolveFocusedInputNode()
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
