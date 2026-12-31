package com.svaram.app.accessibility

import android.graphics.Rect
import android.os.Build
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Deterministic states for Swaram's system-wide automatic floating bubble.
 */
enum class AssistantState(val wireValue: String) {
    HIDDEN("HIDDEN"),
    INPUT_DETECTED("INPUT_DETECTED"),
    KEYBOARD_VISIBLE("KEYBOARD_VISIBLE"),
    READY("READY"),
    RECORDING("RECORDING"),
    PROCESSING("PROCESSING"),
    INSERTING("INSERTING"),
    SUCCESS("SUCCESS"),
    ERROR("ERROR"),
}

enum class TargetEligibilityReason {
    ELIGIBLE,
    NO_TARGET,
    SELF_PACKAGE,
    PAYMENT_APP,
    NOT_EDITABLE,
    NOT_ENABLED,
    NOT_VISIBLE,
    PASSWORD_OR_PIN,
    OFFSCREEN_OR_EMPTY,
}

data class InputTargetMetadata(
    val sessionKey: String,
    val packageName: String,
    val windowId: Int,
    val className: String,
    val inputType: Int,
    val boundsLeft: Int,
    val boundsTop: Int,
    val boundsRight: Int,
    val boundsBottom: Int,
    val isEditable: Boolean,
    val isEnabled: Boolean,
    val isVisibleToUser: Boolean,
    val isPassword: Boolean,
    val isFocused: Boolean,
    val supportsSetText: Boolean,
    val maxTextLength: Int,
)

/**
 * Privacy-safe input-field & IME window inspector. Checks editability, visibility,
 * and rejects password/PIN fields without ever reading or logging field text.
 */
object InputTargetInspector {
    private val paymentApps = setOf(
        "com.google.android.apps.nbu.paisa.user", // Google Pay India
        "com.google.android.apps.walletnfcrel",
        "in.org.npci.upiapp", // BHIM
        "com.phonepe.app",
        "net.one97.paytm",
        "com.dreamplug.androidapp",
    )

    fun isPaymentApp(pkg: String?) = pkg != null && pkg in paymentApps

    private const val TYPE_MASK_CLASS = 0x0000000f
    private const val TYPE_MASK_VARIATION = 0x00000ff0
    private const val TYPE_CLASS_TEXT = 0x00000001
    private const val TYPE_CLASS_NUMBER = 0x00000002

    private const val TYPE_TEXT_VARIATION_PASSWORD = 0x00000080
    private const val TYPE_TEXT_VARIATION_VISIBLE_PASSWORD = 0x00000090
    private const val TYPE_TEXT_VARIATION_WEB_PASSWORD = 0x000000e0
    private const val TYPE_NUMBER_VARIATION_PASSWORD = 0x00000010

    fun isSensitiveInputType(inputType: Int): Boolean {
        if (inputType <= 0) return false
        val inputClass = inputType and TYPE_MASK_CLASS
        val variation = inputType and TYPE_MASK_VARIATION
        return when (inputClass) {
            TYPE_CLASS_TEXT -> variation == TYPE_TEXT_VARIATION_PASSWORD ||
                variation == TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                variation == TYPE_TEXT_VARIATION_WEB_PASSWORD
            TYPE_CLASS_NUMBER -> variation == TYPE_NUMBER_VARIATION_PASSWORD
            else -> false
        }
    }

    fun evaluateEligibility(
        packageName: String?,
        ownPackageName: String,
        isEditable: Boolean,
        isEnabled: Boolean,
        isVisibleToUser: Boolean,
        isPassword: Boolean,
        inputType: Int,
        boundsWidth: Int,
        boundsHeight: Int,
        supportsSetText: Boolean = false,
        isFocused: Boolean = false,
    ): TargetEligibilityReason {
        val pkg = packageName?.trim().orEmpty()
        if (pkg.isEmpty()) return TargetEligibilityReason.NO_TARGET
        if (pkg == ownPackageName) return TargetEligibilityReason.SELF_PACKAGE
        if (isPaymentApp(pkg)) return TargetEligibilityReason.PAYMENT_APP
        if (isPassword || isSensitiveInputType(inputType)) {
            return TargetEligibilityReason.PASSWORD_OR_PIN
        }
        if (!isEnabled) return TargetEligibilityReason.NOT_ENABLED
        val actsAsEditable = isEditable || (isFocused && supportsSetText)
        if (!actsAsEditable) return TargetEligibilityReason.NOT_EDITABLE
        if (!isVisibleToUser) return TargetEligibilityReason.NOT_VISIBLE
        if (boundsWidth <= 0 || boundsHeight <= 0) {
            return TargetEligibilityReason.OFFSCREEN_OR_EMPTY
        }
        return TargetEligibilityReason.ELIGIBLE
    }

    /**
     * Evaluates an AccessibilityWindowInfo.TYPE_INPUT_METHOD rectangle against physical
     * screen dimensions, returning (isVisible, effectiveBottomDockedTopY).
     * Handles standard bottom IMEs, nav-bar overhang, floating keyboards, and fullscreen IME frames.
     */
    fun evaluateImeWindowBounds(
        imeLeft: Int,
        imeTop: Int,
        imeRight: Int,
        imeBottom: Int,
        realScreenWidthPx: Int,
        realScreenHeightPx: Int,
        minImeHeightPx: Int,
    ): Pair<Boolean, Int> {
        val width = imeRight - imeLeft
        val height = imeBottom - imeTop
        if (width <= 0 || height < minImeHeightPx) {
            return false to 0
        }
        if (imeTop >= realScreenHeightPx || imeBottom <= minImeHeightPx) {
            return false to 0
        }
        if (realScreenWidthPx > 0 && (imeRight <= 0 || imeLeft >= realScreenWidthPx)) {
            return false to 0
        }
        // Only treat imeTopY as a docked keyboard ceiling when it sits in the lower portion;
        // fullscreen transparent IME windows (imeTop near 0) must not push the bubble offscreen.
        val effectiveTopY = if (imeTop > realScreenHeightPx / 4) imeTop else 0
        return true to effectiveTopY
    }

    fun inspectNode(
        node: AccessibilityNodeInfo?,
        ownPackageName: String,
    ): Pair<TargetEligibilityReason, InputTargetMetadata?> {
        if (node == null) {
            return TargetEligibilityReason.NO_TARGET to null
        }

        val pkg = node.packageName?.toString()?.trim().orEmpty()
        if (isPaymentApp(pkg)) return TargetEligibilityReason.PAYMENT_APP to null
        val rect = Rect()
        node.getBoundsInScreen(rect)
        val inputType = node.inputType
        val isEditable = node.isEditable
        val isEnabled = node.isEnabled
        val isVisible = node.isVisibleToUser
        val isPassword = node.isPassword
        val isFocused = node.isFocused
        val supportsSetText = node.actionList.any {
            it.id == AccessibilityNodeInfo.ACTION_SET_TEXT
        }

        val reason = evaluateEligibility(
            packageName = pkg,
            ownPackageName = ownPackageName,
            isEditable = isEditable,
            isEnabled = isEnabled,
            isVisibleToUser = isVisible,
            isPassword = isPassword,
            inputType = inputType,
            boundsWidth = rect.width(),
            boundsHeight = rect.height(),
            supportsSetText = supportsSetText,
            isFocused = isFocused,
        )

        val viewId = node.viewIdResourceName.orEmpty()
        val maxLen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            node.maxTextLength
        } else {
            -1
        }

        val meta = InputTargetMetadata(
            sessionKey = "$pkg|${node.windowId}|$viewId|${rect.left},${rect.top}",
            packageName = pkg,
            windowId = node.windowId,
            className = node.className?.toString().orEmpty(),
            inputType = inputType,
            boundsLeft = rect.left,
            boundsTop = rect.top,
            boundsRight = rect.right,
            boundsBottom = rect.bottom,
            isEditable = isEditable || supportsSetText,
            isEnabled = isEnabled,
            isVisibleToUser = isVisible,
            isPassword = isPassword,
            isFocused = isFocused,
            supportsSetText = supportsSetText,
            maxTextLength = maxLen,
        )

        return reason to meta
    }
}

/**
 * Pure deterministic state machine coordinating focus detection, keyboard visibility,
 * recording, processing, direct accessibility insertion, and error recovery.
 */
class AssistantStateMachine {

    data class Transition(
        val previous: AssistantState,
        val current: AssistantState,
        val shouldShowBubble: Boolean,
        val shouldHideBubble: Boolean,
    )

    var currentState: AssistantState = AssistantState.HIDDEN
        private set

    var activeTarget: InputTargetMetadata? = null
        private set

    var keyboardVisible: Boolean = false
        private set

    var imeTopY: Int = 0
        private set

    fun onContextChanged(
        autoBubbleEnabled: Boolean,
        target: InputTargetMetadata?,
        keyboardVisible: Boolean,
        imeTopY: Int,
    ): Transition {
        val prev = currentState
        this.activeTarget = target
        this.keyboardVisible = keyboardVisible
        this.imeTopY = if (keyboardVisible) imeTopY else 0

        // Active transcription lifecycle states must not be torn down mid-dictation
        // unless screen turns off or explicit cancel/completion finishes.
        if (prev == AssistantState.RECORDING ||
            prev == AssistantState.PROCESSING ||
            prev == AssistantState.INSERTING
        ) {
            return Transition(
                previous = prev,
                current = prev,
                shouldShowBubble = false,
                shouldHideBubble = false,
            )
        }

        val next = computeIdleState(
            autoBubbleEnabled = autoBubbleEnabled,
            target = target,
            keyboardVisible = keyboardVisible,
        )
        currentState = next

        val shouldShow = next == AssistantState.READY
        val shouldHide = next != AssistantState.READY &&
            (prev == AssistantState.READY || (next == AssistantState.HIDDEN && prev != AssistantState.HIDDEN))

        return Transition(
            previous = prev,
            current = next,
            shouldShowBubble = shouldShow,
            shouldHideBubble = shouldHide,
        )
    }

    fun onRecordingStarted(): AssistantState {
        currentState = AssistantState.RECORDING
        return currentState
    }

    fun onRecordingCancelled(autoBubbleEnabled: Boolean): AssistantState {
        currentState = computeIdleState(autoBubbleEnabled, activeTarget, keyboardVisible)
        return currentState
    }

    fun onProcessingStarted(): AssistantState {
        currentState = AssistantState.PROCESSING
        return currentState
    }

    fun onInsertionStarted(): AssistantState {
        currentState = AssistantState.INSERTING
        return currentState
    }

    fun onInsertionSucceeded(): AssistantState {
        currentState = AssistantState.SUCCESS
        return currentState
    }

    fun onInsertionFailed(): AssistantState {
        currentState = AssistantState.ERROR
        return currentState
    }

    fun onResultSettled(autoBubbleEnabled: Boolean): Transition {
        val prev = currentState
        val next = computeIdleState(autoBubbleEnabled, activeTarget, keyboardVisible)
        currentState = next
        return Transition(
            previous = prev,
            current = next,
            shouldShowBubble = next == AssistantState.READY,
            shouldHideBubble = next != AssistantState.READY,
        )
    }

    fun onScreenOff(): Transition {
        val prev = currentState
        activeTarget = null
        keyboardVisible = false
        imeTopY = 0
        currentState = AssistantState.HIDDEN
        return Transition(
            previous = prev,
            current = AssistantState.HIDDEN,
            shouldShowBubble = false,
            shouldHideBubble = prev != AssistantState.HIDDEN,
        )
    }

    private fun computeIdleState(
        autoBubbleEnabled: Boolean,
        target: InputTargetMetadata?,
        keyboardVisible: Boolean,
    ): AssistantState {
        if (!autoBubbleEnabled) return AssistantState.HIDDEN
        return when {
            target != null && keyboardVisible -> AssistantState.READY
            target != null -> AssistantState.INPUT_DETECTED
            keyboardVisible -> AssistantState.KEYBOARD_VISIBLE
            else -> AssistantState.HIDDEN
        }
    }
}
