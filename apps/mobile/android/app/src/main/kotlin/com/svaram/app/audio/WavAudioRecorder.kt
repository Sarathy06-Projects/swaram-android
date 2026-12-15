package com.svaram.app.audio

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Explicit, user-initiated 16kHz 16-bit mono PCM WAV recorder using Android AudioRecord.
 * Supports start, pause, resume, stop, and cancel with real PCM amplitude metering.
 */
class WavAudioRecorder(
    private val sampleRateHz: Int = 16_000,
) {
    private val isRecording = AtomicBoolean(false)
    private val isPaused = AtomicBoolean(false)
    private val isCancelled = AtomicBoolean(false)

    private var audioRecord: AudioRecord? = null
    private var workerThread: Thread? = null
    private var outputFile: File? = null
    private var segmentStartMs: Long = 0L
    private var accumulatedMs: Long = 0L

    data class RecordingResult(
        val filePath: String,
        val durationMs: Long,
        val byteSize: Long,
        val dataBytes: Long,
    )

    fun active(): Boolean = isRecording.get()

    fun paused(): Boolean = isPaused.get()

    fun currentDurationMs(): Long {
        if (!isRecording.get()) return 0L
        if (isPaused.get() || segmentStartMs == 0L) return accumulatedMs
        return (accumulatedMs + (System.currentTimeMillis() - segmentStartMs)).coerceAtLeast(0L)
    }

    @SuppressLint("MissingPermission")
    fun start(
        targetFile: File,
        onAmplitude: (Double) -> Unit = {},
        onError: (String) -> Unit,
    ) {
        if (!isRecording.compareAndSet(false, true)) {
            return
        }
        isPaused.set(false)
        isCancelled.set(false)
        accumulatedMs = 0L
        segmentStartMs = 0L

        val minBufferSize = AudioRecord.getMinBufferSize(
            sampleRateHz,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minBufferSize == AudioRecord.ERROR || minBufferSize == AudioRecord.ERROR_BAD_VALUE) {
            isRecording.set(false)
            onError("AUDIO_HARDWARE_UNAVAILABLE")
            return
        }

        val bufferSize = maxOf(minBufferSize * 2, 4096)
        val recorder = createInitializedAudioRecord(bufferSize)
        if (recorder == null) {
            isRecording.set(false)
            onError("AUDIO_RECORD_INIT_FAILED")
            return
        }

        outputFile = targetFile
        audioRecord = recorder
        segmentStartMs = System.currentTimeMillis()

        try {
            recorder.startRecording()
        } catch (_: Exception) {
            recorder.release()
            audioRecord = null
            isRecording.set(false)
            onError("AUDIO_RECORD_START_FAILED")
            return
        }

        workerThread = Thread({
            writeWavStream(recorder, targetFile, bufferSize, onAmplitude, onError)
        }, "SvaramWavRecorder").apply { start() }
    }

    @SuppressLint("MissingPermission")
    private fun createInitializedAudioRecord(bufferSize: Int): AudioRecord? {
        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )
        for (source in sources) {
            val candidate = try {
                AudioRecord(
                    source,
                    sampleRateHz,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferSize,
                )
            } catch (_: Exception) {
                null
            }
            if (candidate != null && candidate.state == AudioRecord.STATE_INITIALIZED) {
                return candidate
            }
            candidate?.release()
        }
        return null
    }

    fun pause(): Boolean {
        if (!isRecording.get() || !isPaused.compareAndSet(false, true)) {
            return false
        }
        if (segmentStartMs > 0L) {
            accumulatedMs += (System.currentTimeMillis() - segmentStartMs).coerceAtLeast(0L)
            segmentStartMs = 0L
        }
        return true
    }

    fun resume(): Boolean {
        if (!isRecording.get() || !isPaused.compareAndSet(true, false)) {
            return false
        }
        segmentStartMs = System.currentTimeMillis()
        return true
    }

    fun stop(): RecordingResult? {
        if (!isRecording.compareAndSet(true, false)) {
            return null
        }

        val totalMs = if (isPaused.get() || segmentStartMs == 0L) {
            accumulatedMs
        } else {
            accumulatedMs + (System.currentTimeMillis() - segmentStartMs).coerceAtLeast(0L)
        }
        isPaused.set(false)
        segmentStartMs = 0L

        releaseHardwareAndJoin()

        val file = outputFile
        outputFile = null
        if (file == null || isCancelled.get()) {
            file?.delete()
            return null
        }

        finalizeWavHeader(file, sampleRateHz)
        val byteSize = file.length()
        val dataBytes = (byteSize - 44L).coerceAtLeast(0L)
        return RecordingResult(
            filePath = file.absolutePath,
            durationMs = totalMs.coerceAtLeast(0L),
            byteSize = byteSize,
            dataBytes = dataBytes,
        )
    }

    fun cancel() {
        isCancelled.set(true)
        if (!isRecording.compareAndSet(true, false)) {
            outputFile?.delete()
            outputFile = null
            return
        }
        isPaused.set(false)
        segmentStartMs = 0L
        accumulatedMs = 0L
        releaseHardwareAndJoin()
        outputFile?.delete()
        outputFile = null
    }

    private fun releaseHardwareAndJoin() {
        try {
            audioRecord?.stop()
        } catch (_: IllegalStateException) {
            // Ignore if already stopped
        }

        try {
            workerThread?.join(1500)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        audioRecord?.release()
        audioRecord = null
        workerThread = null
    }

    private fun writeWavStream(
        recorder: AudioRecord,
        targetFile: File,
        bufferSize: Int,
        onAmplitude: (Double) -> Unit,
        onError: (String) -> Unit,
    ) {
        val buffer = ByteArray(bufferSize)
        var lastAmpEmitMs = 0L
        try {
            FileOutputStream(targetFile).use { fos ->
                fos.write(ByteArray(44))
                while (isRecording.get()) {
                    val read = recorder.read(buffer, 0, buffer.size)
                    if (read > 0) {
                        if (!isPaused.get()) {
                            fos.write(buffer, 0, read)
                            val now = System.currentTimeMillis()
                            if (now - lastAmpEmitMs >= 75L) {
                                lastAmpEmitMs = now
                                onAmplitude(computeNormalizedRms(buffer, read))
                            }
                        } else {
                            onAmplitude(0.0)
                        }
                    } else if (read < 0 && isRecording.get()) {
                        onError("AUDIO_READ_ERROR")
                        break
                    }
                }
                fos.fd.sync()
            }
        } catch (_: Exception) {
            if (isRecording.get() && !isCancelled.get()) {
                onError("AUDIO_WRITE_ERROR")
            }
        }
    }

    companion object {
        fun computeNormalizedRms(pcmBytes: ByteArray, length: Int): Double {
            val sampleCount = length / 2
            if (sampleCount <= 0) return 0.0
            var sumSq = 0.0
            var peak = 0
            var i = 0
            while (i + 1 < length) {
                val lo = pcmBytes[i].toInt() and 0xFF
                val hi = pcmBytes[i + 1].toInt()
                val sample = (hi shl 8) or lo
                val a = abs(sample)
                if (a > peak) peak = a
                sumSq += sample.toDouble() * sample.toDouble()
                i += 2
            }
            val rms = sqrt(sumSq / sampleCount) / 32768.0
            // Slight perceptual curve so normal speaking voice fills waveform bars naturally
            return (rms * 4.5).coerceIn(0.0, 1.0)
        }

        fun finalizeWavHeader(file: File, sampleRateHz: Int) {
            if (!file.exists() || file.length() < 44L) return
            val totalDataLen = (file.length() - 44L).coerceAtLeast(0L)
            val byteRate = sampleRateHz * 2L // 16-bit mono = 2 bytes/sample
            val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
            header.put("RIFF".toByteArray(Charsets.US_ASCII))
            header.putInt((totalDataLen + 36L).toInt())
            header.put("WAVE".toByteArray(Charsets.US_ASCII))
            header.put("fmt ".toByteArray(Charsets.US_ASCII))
            header.putInt(16)
            header.putShort(1)
            header.putShort(1)
            header.putInt(sampleRateHz)
            header.putInt(byteRate.toInt())
            header.putShort(2)
            header.putShort(16)
            header.put("data".toByteArray(Charsets.US_ASCII))
            header.putInt(totalDataLen.toInt())

            RandomAccessFile(file, "rw").use { raf ->
                raf.seek(0)
                raf.write(header.array())
            }
        }
    }
}
