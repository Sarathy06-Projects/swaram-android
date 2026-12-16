package com.svaram.app.service

import android.Manifest
import android.app.ForegroundServiceStartNotAllowedException
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.svaram.app.R
import com.svaram.app.accessibility.InsertionOutcome
import com.svaram.app.accessibility.SvaramAccessibilityService
import com.svaram.app.audio.WavAudioRecorder
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.bridge.RecordingEventBus
import com.svaram.app.language.SpeechConfigSnapshot
import com.svaram.app.network.NativeAuthGrant
import com.svaram.app.network.NativeTranscriptionClient
import com.svaram.app.overlay.SvaramOverlayService
import java.io.File
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.Executors
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/**
 * Foreground service with FOREGROUND_SERVICE_TYPE_MICROPHONE for explicit, user-initiated dictation.
 * Supports start, pause, resume, stop, cancel, AudioFocus interruption handling, max duration cap,
 * and native Deepgram upload when initiated from the Floating Bubble.
 */
class SvaramRecordingService : Service() {

    enum class Phase {
        IDLE,
        RECORDING,
        PAUSED,
        PROCESSING,
        COMPLETED,
        ERROR,
    }

    data class ServiceStatus(
        val phase: Phase,
        val source: String = SOURCE_APP,
        val durationMs: Long = 0L,
        val amplitude: Double = 0.0,
        val transcriptText: String? = null,
        val detectedLanguage: String? = null,
        val chargedSeconds: Int = 0,
        val insertStatus: String? = null,
        val errorCode: String? = null,
        val errorMessage: String? = null,
    )

    fun interface StatusListener {
        fun onRecordingStatusChanged(status: ServiceStatus)
    }

    private val recorder by lazy { WavAudioRecorder(context = applicationContext) }
    private val mainHandler = Handler(Looper.getMainLooper())
    private val workerExecutor = Executors.newFixedThreadPool(2)

    private var activeSource: String = SOURCE_APP
    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var maxDurationSeconds: Int = 120
    private var isTranscribingNative = false
    private var activeSessionConfig = SpeechConfigSnapshot()
    private var preAuthFuture: Future<NativeAuthGrant>? = null

    private var lastOverlaySecSynced: Long = -1L

    private val durationTicker = object : Runnable {
        override fun run() {
            if (!recorder.active()) return
            val elapsedMs = recorder.currentDurationMs()
            val maxMs = maxDurationSeconds * 1000L
            if (!recorder.paused() && elapsedMs >= maxMs) {
                handleStop()
                return
            }
            val currentPhase = if (recorder.paused()) Phase.PAUSED else Phase.RECORDING
            RecordingEventBus.emit(
                "duration",
                mapOf(
                    "durationMs" to elapsedMs,
                    "paused" to recorder.paused(),
                    "maxDurationSeconds" to maxDurationSeconds,
                ),
            )
            notifyListeners(
                ServiceStatus(
                    phase = currentPhase,
                    source = activeSource,
                    durationMs = elapsedMs,
                ),
            )
            val sec = elapsedMs / 1000L
            if (sec != lastOverlaySecSynced) {
                lastOverlaySecSynced = sec
                updateOverlayIfActive(currentPhase, elapsedMs)
            }
            mainHandler.postDelayed(this, 250L)
        }
    }

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        when (focusChange) {
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK,
            AudioManager.AUDIOFOCUS_LOSS -> {
                if (recorder.active() && !recorder.paused()) {
                    handlePause()
                }
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> {
                val requestedSource = intent.getStringExtra(EXTRA_SOURCE) ?: SOURCE_APP
                handleStart(requestedSource)
            }
            ACTION_PAUSE -> handlePause()
            ACTION_RESUME -> handleResume()
            ACTION_STOP -> handleStop()
            ACTION_CANCEL -> handleCancel()
        }
        return START_NOT_STICKY
    }

    private fun handleStart(source: String) {
        if (isTranscribingNative) {
            RecordingEventBus.emit(
                "processing",
                mapOf("durationMs" to 0L, "source" to activeSource),
            )
            return
        }
        if (recorder.active()) {
            val elapsed = recorder.currentDurationMs()
            RecordingEventBus.emit(
                if (recorder.paused()) "paused" else "started",
                mapOf(
                    "source" to activeSource,
                    "durationMs" to elapsed,
                    "maxDurationSeconds" to maxDurationSeconds,
                ),
            )
            return
        }

        val hasMicPermission = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasMicPermission) {
            emitError(
                source = source,
                code = "MICROPHONE_PERMISSION_DENIED",
                message = "Microphone permission is required to record voice.",
            )
            stopSelf()
            return
        }

        activeSource = source
        activeSource = source
        maxDurationSeconds = NativeSessionStore.getMaxRecordingSeconds(this)
        // Capture speech configuration once per session so mid-recording edits apply only to the next session.
        activeSessionConfig = NativeSessionStore.getSpeechPreferencesSnapshot(this)

        ensureNotificationChannel()
        val notification = buildNotification(isPaused = false, statusText = getString(R.string.recording_notification_text))

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Exception) {
            val isFgsBlocked = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                e is ForegroundServiceStartNotAllowedException
            emitError(
                source = source,
                code = if (isFgsBlocked) "BACKGROUND_MIC_RESTRICTED" else "FOREGROUND_START_FAILED",
                message = if (isFgsBlocked) {
                    "Android blocked background microphone start. Open Swaram or tap again."
                } else {
                    "Unable to start microphone foreground service."
                },
            )
            stopSelf()
            return
        }

        requestAudioFocus()

        val outFile = File(cacheDir, "svaram_dictation_${System.currentTimeMillis()}.wav")
        recorder.start(
            targetFile = outFile,
            onAmplitude = { amp ->
                RecordingEventBus.emit(
                    "amplitude",
                    mapOf("amplitude" to amp, "durationMs" to recorder.currentDurationMs()),
                )
            },
            onError = { errorCode ->
                mainHandler.post {
                    abandonAudioFocus()
                    emitError(
                        source = activeSource,
                        code = errorCode,
                        message = "Microphone capture failed ($errorCode).",
                    )
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                }
            },
        )

        if (recorder.active()) {
            hasRunningSession = true
            SvaramAccessibilityService.onRecordingStartedFromOverlayOrApp()
            val willUseFlutter = source == SOURCE_APP && RecordingEventBus.hasActiveListener()
            preAuthFuture = if (!willUseFlutter) {
                workerExecutor.submit<NativeAuthGrant> {
                    NativeTranscriptionClient.preAuthorize(
                        context = applicationContext,
                        sessionConfig = activeSessionConfig,
                        estimatedSec = maxDurationSeconds,
                    )
                }
            } else {
                null
            }
            RecordingEventBus.emit(
                "started",
                mapOf(
                    "filePath" to outFile.absolutePath,
                    "source" to activeSource,
                    "maxDurationSeconds" to maxDurationSeconds,
                ),
            )
            notifyListeners(
                ServiceStatus(
                    phase = Phase.RECORDING,
                    source = activeSource,
                    durationMs = 0L,
                ),
            )
            lastOverlaySecSynced = 0L
            updateOverlayIfActive(Phase.RECORDING, 0L)
            mainHandler.post(durationTicker)
        }
    }

    private fun handlePause() {
        if (recorder.pause()) {
            val elapsed = recorder.currentDurationMs()
            updateNotification(isPaused = true, statusText = "Dictation paused · Tap Resume or Stop")
            RecordingEventBus.emit("paused", mapOf("durationMs" to elapsed))
            notifyListeners(ServiceStatus(phase = Phase.PAUSED, source = activeSource, durationMs = elapsed))
            updateOverlayIfActive(Phase.PAUSED, elapsed)
        }
    }

    private fun handleResume() {
        if (recorder.resume()) {
            val elapsed = recorder.currentDurationMs()
            updateNotification(isPaused = false, statusText = getString(R.string.recording_notification_text))
            RecordingEventBus.emit("resumed", mapOf("durationMs" to elapsed))
            notifyListeners(ServiceStatus(phase = Phase.RECORDING, source = activeSource, durationMs = elapsed))
            updateOverlayIfActive(Phase.RECORDING, elapsed)
        }
    }

    private fun cancelPreAuth(reasonCode: String = "CANCELLED") {
        val pending = preAuthFuture
        preAuthFuture = null
        if (pending != null) {
            workerExecutor.execute {
                try {
                    if (pending.isDone) {
                        NativeTranscriptionClient.abandonAuthorizedJob(pending.get(), reasonCode)
                    } else {
                        pending.cancel(true)
                    }
                } catch (_: Exception) {
                    // Best-effort cleanup
                }
            }
        }
    }

    private fun handleCancel() {
        hasRunningSession = false
        mainHandler.removeCallbacks(durationTicker)
        abandonAudioFocus()
        cancelPreAuth("CANCELLED")
        recorder.cancel()
        isTranscribingNative = false
        SvaramAccessibilityService.onRecordingCancelled()
        RecordingEventBus.emit("cancelled")
        notifyListeners(ServiceStatus(phase = Phase.IDLE, source = activeSource))
        updateOverlayIfActive(Phase.IDLE, 0L)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun handleStop() {
        mainHandler.removeCallbacks(durationTicker)
        abandonAudioFocus()
        val sessionPreAuth = preAuthFuture
        preAuthFuture = null
        val result = recorder.stop()
        if (result == null) {
            hasRunningSession = false
            preAuthFuture = sessionPreAuth
            cancelPreAuth("CANCELLED")
            SvaramAccessibilityService.onRecordingCancelled()
            RecordingEventBus.emit("idle")
            notifyListeners(ServiceStatus(phase = Phase.IDLE, source = activeSource))
            updateOverlayIfActive(Phase.IDLE, 0L)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }

        if (result.dataBytes <= 0L) {
            hasRunningSession = false
            preAuthFuture = sessionPreAuth
            cancelPreAuth("RECORDING_TOO_SHORT")
            File(result.filePath).delete()
            SvaramAccessibilityService.onRecordingCancelled()
            emitError(
                source = activeSource,
                code = "RECORDING_TOO_SHORT",
                message = "Recording was empty or too short. Please speak clearly before tapping Stop.",
            )
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }

        val shouldUseFlutterPipeline =
            activeSource == SOURCE_APP && RecordingEventBus.hasActiveListener()

        if (shouldUseFlutterPipeline) {
            hasRunningSession = false
            preAuthFuture = sessionPreAuth
            cancelPreAuth("HANDOFF_TO_FLUTTER")
            RecordingEventBus.emit(
                "stopped",
                mapOf(
                    "filePath" to result.filePath,
                    "durationMs" to result.durationMs,
                    "byteSize" to result.byteSize,
                ),
            )
            notifyListeners(ServiceStatus(phase = Phase.IDLE, source = activeSource))
            updateOverlayIfActive(Phase.IDLE, 0L)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }

        // Background / Overlay pipeline runs completely natively
        isTranscribingNative = true
        SvaramAccessibilityService.onProcessingStarted()
        updateNotification(isPaused = false, statusText = "Transcribing your speech...")
        RecordingEventBus.emit("processing", mapOf("durationMs" to result.durationMs))
        notifyListeners(
            ServiceStatus(
                phase = Phase.PROCESSING,
                source = activeSource,
                durationMs = result.durationMs,
            ),
        )
        updateOverlayIfActive(Phase.PROCESSING, result.durationMs)

        val deliveredEarly = AtomicBoolean(false)
        val deliveredStatusRef = AtomicReference<String?>(null)
        workerExecutor.execute {
            val outcome = NativeTranscriptionClient.transcribeWavFile(
                context = applicationContext,
                filePath = result.filePath,
                durationMs = result.durationMs,
                sessionConfig = activeSessionConfig,
                preAuthFuture = sessionPreAuth,
                onTranscriptReady = { text, detectedLang, _ ->
                    if (deliveredEarly.compareAndSet(false, true)) {
                        mainHandler.post {
                            val status = if (text.isNotEmpty()) {
                                SvaramAccessibilityService.insertTextIntoActiveTarget(text).wireValue
                            } else {
                                InsertionOutcome.EMPTY_TEXT.wireValue
                            }
                            deliveredStatusRef.set(status)
                            if (NativeSessionStore.isFloatingBubbleEnabled(applicationContext) || activeSource == SOURCE_OVERLAY) {
                                SvaramOverlayService.deliverResult(
                                    applicationContext,
                                    text,
                                    status,
                                    detectedLang,
                                )
                            }
                        }
                    }
                },
            )

            mainHandler.post {
                hasRunningSession = false
                isTranscribingNative = false
                if (outcome.ok) {
                    val text = outcome.transcriptText
                    val deliveryStatus = if (!deliveredEarly.get()) {
                        val st = if (text.isNotEmpty()) {
                            SvaramAccessibilityService.insertTextIntoActiveTarget(text).wireValue
                        } else {
                            InsertionOutcome.EMPTY_TEXT.wireValue
                        }
                        if (NativeSessionStore.isFloatingBubbleEnabled(applicationContext) || activeSource == SOURCE_OVERLAY) {
                            SvaramOverlayService.deliverResult(
                                applicationContext,
                                text,
                                st,
                                outcome.detectedLanguage,
                            )
                        }
                        st
                    } else {
                        deliveredStatusRef.get() ?: InsertionOutcome.EMPTY_TEXT.wireValue
                    }

                    RecordingEventBus.emit(
                        "native_completed",
                        mapOf(
                            "source" to activeSource,
                            "transcriptText" to text,
                            "detectedLanguage" to outcome.detectedLanguage,
                            "detectedLanguages" to outcome.detectedLanguages,
                            "chargedSeconds" to outcome.chargedSeconds,
                            "durationMs" to result.durationMs,
                            "insertStatus" to deliveryStatus,
                        ),
                    )
                    notifyListeners(
                        ServiceStatus(
                            phase = Phase.COMPLETED,
                            source = activeSource,
                            durationMs = result.durationMs,
                            transcriptText = text,
                            detectedLanguage = outcome.detectedLanguage,
                            chargedSeconds = outcome.chargedSeconds,
                            insertStatus = deliveryStatus,
                        ),
                    )
                } else if (!deliveredEarly.get()) {
                    SvaramAccessibilityService.onRecordingCancelled()
                    emitError(
                        source = activeSource,
                        code = outcome.errorCode ?: "TRANSCRIPTION_FAILED",
                        message = outcome.errorMessage ?: "Transcription failed.",
                    )
                }

                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
    }

    private fun emitError(source: String, code: String, message: String) {
        hasRunningSession = false
        RecordingEventBus.emit(
            "error",
            mapOf("code" to code, "message" to message, "source" to source),
        )
        notifyListeners(
            ServiceStatus(
                phase = Phase.ERROR,
                source = source,
                errorCode = code,
                errorMessage = message,
            ),
        )
        if (NativeSessionStore.isFloatingBubbleEnabled(applicationContext)) {
            SvaramOverlayService.deliverError(applicationContext, code, message)
        }
    }

    private fun updateOverlayIfActive(phase: Phase, durationMs: Long) {
        if (!NativeSessionStore.isFloatingBubbleEnabled(this)) return
        SvaramOverlayService.syncState(this, phase.name, durationMs)
    }

    private fun requestAudioFocus() {
        val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audioManager = manager
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANT)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            .setOnAudioFocusChangeListener(focusChangeListener, mainHandler)
            .build()
        focusRequest = req
        manager.requestAudioFocus(req)
    }

    private fun abandonAudioFocus() {
        val req = focusRequest ?: return
        audioManager?.abandonAudioFocusRequest(req)
        focusRequest = null
    }

    override fun onDestroy() {
        hasRunningSession = false
        mainHandler.removeCallbacks(durationTicker)
        abandonAudioFocus()
        if (recorder.active()) {
            recorder.cancel()
        }
        workerExecutor.shutdown()
        super.onDestroy()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            val channel = NotificationChannel(
                CHANNEL_ID,
                getString(R.string.recording_channel_name),
                NotificationManager.IMPORTANCE_LOW,
            )
            manager.createNotificationChannel(channel)
        }
    }

    private fun updateNotification(isPaused: Boolean, statusText: String) {
        val manager = getSystemService(NotificationManager::class.java)
        manager.notify(NOTIFICATION_ID, buildNotification(isPaused, statusText))
    }

    private fun buildNotification(isPaused: Boolean, statusText: String): Notification {
        val stopIntent = Intent(this, SvaramRecordingService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val cancelIntent = Intent(this, SvaramRecordingService::class.java).apply {
            action = ACTION_CANCEL
        }
        val cancelPendingIntent = PendingIntent.getService(
            this,
            2,
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val toggleIntent = Intent(this, SvaramRecordingService::class.java).apply {
            action = if (isPaused) ACTION_RESUME else ACTION_PAUSE
        }
        val togglePendingIntent = PendingIntent.getService(
            this,
            3,
            toggleIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_swaram_stat)
            .setColor(0xFF4697CF.toInt())
            .setContentTitle(
                if (isPaused) "Swaram dictation paused" else getString(R.string.recording_notification_title),
            )
            .setContentText(statusText)
            .setOngoing(true)
            .addAction(
                if (isPaused) android.R.drawable.ic_media_play else android.R.drawable.ic_media_pause,
                if (isPaused) "Resume" else "Pause",
                togglePendingIntent,
            )
            .addAction(android.R.drawable.ic_menu_save, "Stop", stopPendingIntent)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Cancel", cancelPendingIntent)
            .build()
    }

    companion object {
        const val ACTION_START = "com.svaram.app.action.START_RECORDING"
        const val ACTION_PAUSE = "com.svaram.app.action.PAUSE_RECORDING"
        const val ACTION_RESUME = "com.svaram.app.action.RESUME_RECORDING"
        const val ACTION_STOP = "com.svaram.app.action.STOP_RECORDING"
        const val ACTION_CANCEL = "com.svaram.app.action.CANCEL_RECORDING"
        const val EXTRA_SOURCE = "source"

        const val SOURCE_APP = "app"
        const val SOURCE_OVERLAY = "overlay"

        private const val CHANNEL_ID = "svaram_recording_channel"
        private const val NOTIFICATION_ID = 4201

        @Volatile
        private var hasRunningSession: Boolean = false

        private val listeners = CopyOnWriteArraySet<StatusListener>()

        fun addListener(listener: StatusListener) {
            listeners.add(listener)
        }

        fun removeListener(listener: StatusListener) {
            listeners.remove(listener)
        }

        private fun notifyListeners(status: ServiceStatus) {
            listeners.forEach { it.onRecordingStatusChanged(status) }
        }

        fun startRecording(context: Context, source: String = SOURCE_APP) {
            val intent = Intent(context, SvaramRecordingService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_SOURCE, source)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun pauseRecording(context: Context) {
            context.startService(
                Intent(context, SvaramRecordingService::class.java).apply { action = ACTION_PAUSE },
            )
        }

        fun resumeRecording(context: Context) {
            context.startService(
                Intent(context, SvaramRecordingService::class.java).apply { action = ACTION_RESUME },
            )
        }

        fun stopRecording(context: Context) {
            context.startService(
                Intent(context, SvaramRecordingService::class.java).apply { action = ACTION_STOP },
            )
        }

        fun cancelRecording(context: Context) {
            context.startService(
                Intent(context, SvaramRecordingService::class.java).apply { action = ACTION_CANCEL },
            )
        }

        fun cancelActiveRecording(context: Context) {
            if (!hasRunningSession) return
            hasRunningSession = false
            cancelRecording(context)
        }
    }
}
