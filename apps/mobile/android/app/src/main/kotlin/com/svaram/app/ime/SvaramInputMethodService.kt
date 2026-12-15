package com.svaram.app.ime

import android.content.Intent
import android.inputmethodservice.InputMethodService
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.Button
import android.widget.TextView
import com.svaram.app.MainActivity
import com.svaram.app.R
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.permissions.PermissionManager
import com.svaram.app.service.SvaramRecordingService

/**
 * Native Android InputMethodService for Svaram.
 * Inserts dictated text into the currently focused field using InputConnection.commitText().
 * Listens directly to SvaramRecordingService so voice dictation and text insertion work in
 * any supported third-party app even when MainActivity is not running.
 */
class SvaramInputMethodService : InputMethodService(), SvaramRecordingService.StatusListener {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var statusView: TextView? = null
    private var dictateButton: Button? = null
    private var currentPhase = SvaramRecordingService.Phase.IDLE
    private var currentDurationMs = 0L

    override fun onCreate() {
        super.onCreate()
        activeService = this
        SvaramRecordingService.addListener(this)
    }

    override fun onDestroy() {
        SvaramRecordingService.removeListener(this)
        if (activeService === this) {
            activeService = null
        }
        mainHandler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    override fun onCreateInputView(): View {
        val view = layoutInflater.inflate(R.layout.svaram_keyboard_view, null)
        statusView = view.findViewById(R.id.svaram_ime_status)
        dictateButton = view.findViewById(R.id.btn_dictate)

        view.findViewById<Button>(R.id.btn_switch_ime).setOnClickListener {
            if (!switchToNextInputMethod(false)) {
                PermissionManager.showInputMethodPicker(this)
            }
        }

        view.findViewById<Button>(R.id.btn_backspace).setOnClickListener {
            currentInputConnection?.deleteSurroundingText(1, 0)
        }

        view.findViewById<Button>(R.id.btn_enter).setOnClickListener {
            sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER)
        }

        dictateButton?.setOnClickListener {
            if (isRestrictedInputField(currentInputEditorInfo)) {
                statusView?.setText(R.string.ime_restricted_field)
                RecordingEventBus.emit("ime_restricted_field")
                return@setOnClickListener
            }

            if (!PermissionManager.hasMicrophonePermission(this)) {
                statusView?.text = "Microphone permission required"
                val launchIntent = Intent(this, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(launchIntent)
                return@setOnClickListener
            }

            when (currentPhase) {
                SvaramRecordingService.Phase.RECORDING,
                SvaramRecordingService.Phase.PAUSED -> {
                    SvaramRecordingService.stopRecording(this)
                }
                SvaramRecordingService.Phase.PROCESSING -> {
                    // Wait for current upload
                }
                else -> {
                    SvaramRecordingService.startRecording(
                        this,
                        source = SvaramRecordingService.SOURCE_IME,
                    )
                }
            }
        }

        updateUiState()
        return view
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        updateUiState()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        super.onFinishInputView(finishingInput)
        if (currentPhase == SvaramRecordingService.Phase.RECORDING ||
            currentPhase == SvaramRecordingService.Phase.PAUSED
        ) {
            SvaramRecordingService.stopRecording(this)
        }
    }

    override fun onRecordingStatusChanged(status: SvaramRecordingService.ServiceStatus) {
        mainHandler.post {
            currentPhase = status.phase
            currentDurationMs = status.durationMs
            updateUiState(status.errorMessage)
            if (status.phase == SvaramRecordingService.Phase.COMPLETED ||
                status.phase == SvaramRecordingService.Phase.ERROR
            ) {
                mainHandler.postDelayed({
                    if (currentPhase == SvaramRecordingService.Phase.COMPLETED ||
                        currentPhase == SvaramRecordingService.Phase.ERROR
                    ) {
                        currentPhase = SvaramRecordingService.Phase.IDLE
                        updateUiState()
                    }
                }, 1800L)
            }
        }
    }

    fun insertDictatedText(text: String): CommitResult {
        val ic = currentInputConnection ?: return CommitResult.NO_INPUT_CONNECTION
        val editorInfo = currentInputEditorInfo
        if (isRestrictedInputField(editorInfo)) {
            return CommitResult.RESTRICTED_FIELD
        }
        if (text.isEmpty()) {
            return CommitResult.EMPTY_TEXT
        }

        val committed = commitWithLeadingSpaceIfNeeded(ic, text)
        currentPhase = if (committed) SvaramRecordingService.Phase.COMPLETED else SvaramRecordingService.Phase.IDLE
        updateUiState()
        return if (committed) CommitResult.SUCCESS else CommitResult.COMMIT_FAILED
    }

    private fun updateUiState(errorMessage: String? = null) {
        val restricted = isRestrictedInputField(currentInputEditorInfo)
        if (restricted) {
            statusView?.setText(R.string.ime_restricted_field)
            dictateButton?.isEnabled = false
            dictateButton?.text = "Disabled"
            return
        }

        when (currentPhase) {
            SvaramRecordingService.Phase.RECORDING -> {
                val sec = (currentDurationMs / 1000L).toInt()
                statusView?.text = String.format("Recording %02d:%02d · Tap Stop", sec / 60, sec % 60)
                dictateButton?.isEnabled = true
                dictateButton?.text = "Stop"
            }
            SvaramRecordingService.Phase.PAUSED -> {
                statusView?.text = "Recording paused · Tap Stop to transcribe"
                dictateButton?.isEnabled = true
                dictateButton?.text = "Stop"
            }
            SvaramRecordingService.Phase.PROCESSING -> {
                statusView?.text = "Transcribing with Nova-3…"
                dictateButton?.isEnabled = false
                dictateButton?.text = "Working…"
            }
            SvaramRecordingService.Phase.COMPLETED -> {
                statusView?.text = "Inserted ✓"
                dictateButton?.isEnabled = true
                dictateButton?.text = "Dictate"
            }
            SvaramRecordingService.Phase.ERROR -> {
                statusView?.text = errorMessage ?: "Unable to transcribe audio."
                dictateButton?.isEnabled = true
                dictateButton?.text = "Retry"
            }
            SvaramRecordingService.Phase.IDLE -> {
                statusView?.setText(R.string.ime_dictate)
                dictateButton?.isEnabled = true
                dictateButton?.text = "Dictate"
            }
        }
    }

    enum class CommitResult {
        SUCCESS,
        NO_INPUT_CONNECTION,
        RESTRICTED_FIELD,
        EMPTY_TEXT,
        COMMIT_FAILED,
    }

    companion object {
        @Volatile
        private var activeService: SvaramInputMethodService? = null

        private val NO_LEADING_SPACE_PUNCT = setOf('.', ',', '!', '?', ';', ':', ')', ']')

        fun commitFromHost(text: String): CommitResult {
            val service = activeService ?: return CommitResult.NO_INPUT_CONNECTION
            return service.insertDictatedText(text)
        }

        fun isRestrictedInputField(editorInfo: EditorInfo?): Boolean {
            if (editorInfo == null) return false
            val inputType = editorInfo.inputType
            val klass = inputType and InputType.TYPE_MASK_CLASS
            val variation = inputType and InputType.TYPE_MASK_VARIATION

            if (klass == InputType.TYPE_CLASS_TEXT) {
                return variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
            }
            if (klass == InputType.TYPE_CLASS_NUMBER) {
                return variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
            }
            return false
        }

        fun commitWithLeadingSpaceIfNeeded(ic: InputConnection, text: String): Boolean {
            val before = ic.getTextBeforeCursor(1, 0)
            val firstChar = text.firstOrNull()
            val needsSpace = !before.isNullOrEmpty() &&
                !before.last().isWhitespace() &&
                firstChar != null &&
                !firstChar.isWhitespace() &&
                firstChar !in NO_LEADING_SPACE_PUNCT
            val payload = if (needsSpace) " $text" else text
            return ic.commitText(payload, 1)
        }
    }
}
