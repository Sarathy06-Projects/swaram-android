package com.svaram.app.audio

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * High-clarity explicit voice-to-text recorder using Android AudioRecord:
 * - Routes close-talk wired/USB/BLE headsets or primary builtin mic via AudioDeviceInfo.
 * - Prefers AudioSource.VOICE_RECOGNITION without stacking legacy double-NS artifacts
 *   (attaches hardware NoiseSuppressor only on plain AudioSource.MIC fallback).
 * - Captures native 48 kHz 32-bit float (or PCM16) and applies a 25-tap Blackman
 *   linear-phase FIR decimator down to clean anti-aliased 16 kHz mono WAV.
 * - Preserves trailing syllables via a 90 ms tail flush & full hardware drain on stop().
 * - Post-processes via AudioDspProcessor (voiced-frame 85th-percentile RMS normalization,
 *   soft-knee peak limiting, 15 ms cosine fades, and 140 ms trailing comfort silence).
 */
class WavAudioRecorder(
    private val context: Context? = null,
    private val preferredOutputRateHz: Int = 16_000,
) {
    private val isRecording = AtomicBoolean(false)
    private val isCapturing = AtomicBoolean(false)
    private val isPaused = AtomicBoolean(false)
    private val isCancelled = AtomicBoolean(false)

    private var captureSampleRateHz: Int = 48_000
    private var outputSampleRateHz: Int = preferredOutputRateHz
    private var useFloatEncoding: Boolean = false
    private var useDecimator48To16: Boolean = false
    private var audioRecord: AudioRecord? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private var workerThread: Thread? = null
    private var outputFile: File? = null
    private var segmentStartMs: Long = 0L
    private var accumulatedMs: Long = 0L

    data class RecordingResult(
        val filePath: String,
        val durationMs: Long,
        val byteSize: Long,
        val dataBytes: Long,
        val voicedFramesCount: Int = 0,
    )

    private data class CaptureSetup(
        val recorder: AudioRecord,
        val captureRateHz: Int,
        val outputRateHz: Int,
        val isFloat: Boolean,
        val decimate48To16: Boolean,
        val source: Int,
        val bufferBytes: Int,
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
        if (workerThread?.isAlive == true && !isRecording.get()) {
            onError("AUDIO_DEVICE_BUSY")
            return
        }
        if (!isRecording.compareAndSet(false, true)) {
            return
        }
        isCapturing.set(true)
        isPaused.set(false)
        isCancelled.set(false)
        accumulatedMs = 0L
        segmentStartMs = 0L

        val setup = createBestCaptureSetup()
        if (setup == null) {
            isCapturing.set(false)
            isRecording.set(false)
            onError("AUDIO_RECORD_INIT_FAILED")
            return
        }

        captureSampleRateHz = setup.captureRateHz
        outputSampleRateHz = setup.outputRateHz
        useFloatEncoding = setup.isFloat
        useDecimator48To16 = setup.decimate48To16
        outputFile = targetFile
        audioRecord = setup.recorder

        // Avoid stacking legacy WebRTC NoiseSuppressor onto VOICE_RECOGNITION HALs
        noiseSuppressor = if (setup.source == MediaRecorder.AudioSource.MIC) {
            try {
                if (NoiseSuppressor.isAvailable()) {
                    NoiseSuppressor.create(setup.recorder.audioSessionId)?.apply {
                        enabled = true
                    }
                } else {
                    null
                }
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
        segmentStartMs = System.currentTimeMillis()

        try {
            setup.recorder.startRecording()
        } catch (_: Exception) {
            releaseNoiseSuppressor()
            setup.recorder.release()
            audioRecord = null
            isCapturing.set(false)
            isRecording.set(false)
            onError("AUDIO_RECORD_START_FAILED")
            return
        }

        workerThread = Thread({
            writeWavStream(setup, targetFile, onAmplitude, onError)
        }, "SvaramWavRecorder").apply { start() }
    }

    @SuppressLint("MissingPermission")
    private fun createBestCaptureSetup(): CaptureSetup? {
        val preferredDevice = findPreferredInputDevice(context)
        val candidates = mutableListOf<Triple<Int, Int, Boolean>>()
        // 1. Highest fidelity: native 48 kHz ADC float/PCM16 -> clean FIR decimation to 16 kHz
        if (preferredOutputRateHz == 16_000) {
            candidates.add(Triple(48_000, AudioFormat.ENCODING_PCM_FLOAT, true))
            candidates.add(Triple(48_000, AudioFormat.ENCODING_PCM_16BIT, true))
        }
        // 2. Direct fallback
        candidates.add(Triple(preferredOutputRateHz, AudioFormat.ENCODING_PCM_16BIT, false))
        candidates.add(Triple(44_100, AudioFormat.ENCODING_PCM_16BIT, false))

        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )

        for ((rateHz, encoding, decimate) in candidates) {
            val minBuf = AudioRecord.getMinBufferSize(
                rateHz,
                AudioFormat.CHANNEL_IN_MONO,
                encoding,
            )
            if (minBuf == AudioRecord.ERROR || minBuf == AudioRecord.ERROR_BAD_VALUE) {
                continue
            }
            val bytesPerSample = if (encoding == AudioFormat.ENCODING_PCM_FLOAT) 4 else 2
            val bufferSize = maxOf(minBuf * 3, (rateHz / 10) * bytesPerSample * 2, 16_384)

            for (source in sources) {
                val recorder = try {
                    AudioRecord.Builder()
                        .setAudioSource(source)
                        .setAudioFormat(
                            AudioFormat.Builder()
                                .setEncoding(encoding)
                                .setSampleRate(rateHz)
                                .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                                .build(),
                        )
                        .setBufferSizeInBytes(bufferSize)
                        .build()
                } catch (_: Exception) {
                    null
                }
                if (recorder != null && recorder.state == AudioRecord.STATE_INITIALIZED &&
                    recorder.sampleRate == rateHz && recorder.channelCount == 1 && recorder.audioFormat == encoding) {
                    if (preferredDevice != null) {
                        try {
                            recorder.preferredDevice = preferredDevice
                        } catch (_: Exception) {
                            // Fall back to default HAL routing cleanly
                        }
                    }
                    return CaptureSetup(
                        recorder = recorder,
                        captureRateHz = rateHz,
                        outputRateHz = if (decimate) 16_000 else rateHz,
                        isFloat = encoding == AudioFormat.ENCODING_PCM_FLOAT,
                        decimate48To16 = decimate,
                        source = source,
                        bufferBytes = bufferSize,
                    )
                }
                recorder?.release()
            }
        }
        return null
    }

    private fun findPreferredInputDevice(ctx: Context?): AudioDeviceInfo? {
        val manager = ctx?.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return null
        val inputs = try {
            manager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        } catch (_: Exception) {
            return null
        }

        val priorityTypes = buildList {
            add(AudioDeviceInfo.TYPE_USB_HEADSET)
            add(AudioDeviceInfo.TYPE_USB_DEVICE)
            add(AudioDeviceInfo.TYPE_WIRED_HEADSET)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(AudioDeviceInfo.TYPE_BLE_HEADSET)
            }
            add(AudioDeviceInfo.TYPE_BUILTIN_MIC)
        }

        for (targetType in priorityTypes) {
            val match = inputs.firstOrNull { it.type == targetType && it.isSource }
            if (match != null) return match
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
        if (!isRecording.get()) {
            return null
        }

        val wasPaused = isPaused.get()
        val totalMs = if (wasPaused || segmentStartMs == 0L) {
            accumulatedMs
        } else {
            accumulatedMs + (System.currentTimeMillis() - segmentStartMs).coerceAtLeast(0L)
        }
        if (!wasPaused) {
            try {
                Thread.sleep(90L)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }

        isCapturing.set(false)
        segmentStartMs = 0L

        // Keep discarding paused audio until the read thread has actually stopped.
        releaseHardwareAndJoin()
        isPaused.set(false)
        isRecording.set(false)

        val file = outputFile
        if (file == null || isCancelled.get()) {
            file?.delete()
            return null
        }

        check(workerThread?.isAlive != true) { "PCM writer did not finish" }
        val dataBytes = (file.length() - 44L).coerceAtLeast(0L)
        // Ignore tail padding when deciding if at least 150 ms was captured.
        val minimumBytes = outputSampleRateHz * 2L * 150 / 1000
        if (dataBytes < minimumBytes) {
            outputFile = null
            return RecordingResult(file.absolutePath, totalMs, file.length(), 0L, 0)
        }
        val enhancement = postProcessAndFinalizeWav(file, outputSampleRateHz)
        if (context?.applicationInfo?.flags?.and(android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) == android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) {
            android.util.Log.d("SwaramSpeech", "capture rate=$captureSampleRateHz out=$outputSampleRateHz pcmMs=${dataBytes*500/outputSampleRateHz} wallMs=$totalMs dsp=$enhancement")
        }
        val byteSize = file.length()
        outputFile = null
        return RecordingResult(
            filePath = file.absolutePath,
            durationMs = totalMs.coerceAtLeast(0L),
            byteSize = byteSize,
            dataBytes = dataBytes,
            voicedFramesCount = enhancement.voicedFramesCount,
        )
    }

    fun cancel() {
        isCancelled.set(true)
        isCapturing.set(false)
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

    private fun releaseNoiseSuppressor() {
        try {
            noiseSuppressor?.release()
        } catch (_: Exception) {
            // Ignore
        }
        noiseSuppressor = null
    }

    private fun releaseHardwareAndJoin() {
        try {
            audioRecord?.stop()
        } catch (_: IllegalStateException) {
            // Ignore if already stopped
        }

        try {
            workerThread?.join(800)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        releaseNoiseSuppressor()
        audioRecord?.release()
        audioRecord = null
        if (workerThread?.isAlive != true) workerThread = null
    }

    private fun writeWavStream(
        setup: CaptureSetup,
        targetFile: File,
        onAmplitude: (Double) -> Unit,
        onError: (String) -> Unit,
    ) {
        val recorder = setup.recorder
        val samplesPerChunk = ((setup.captureRateHz / 25) / 3) * 3 // ~40ms divisible by 3
        val floatChunk = if (setup.isFloat) FloatArray(samplesPerChunk) else FloatArray(0)
        val byteChunk = if (setup.isFloat) ByteArray(0) else ByteArray(samplesPerChunk * 2)
        val workDoubles = DoubleArray(samplesPerChunk)
        val outBytesBuffer = ByteArray(samplesPerChunk * 2)

        val decimator = if (setup.decimate48To16) AudioDspProcessor.Streaming48To16Decimator() else null
        val hpAlpha = if (setup.captureRateHz >= 40_000) 0.994 else 0.985
        var hpPrevX = 0.0
        var hpPrevY = 0.0
        var lastAmpEmitMs = 0L
        var capturedSamples = 0L
        var clippedSamples = 0L

        try {
            FileOutputStream(targetFile).use { fos ->
                fos.write(ByteArray(44))
                while (!isCancelled.get()) {
                    val sampleReadCount: Int
                    if (setup.isFloat) {
                        val r = recorder.read(floatChunk, 0, floatChunk.size, AudioRecord.READ_BLOCKING)
                        if (r > 0) {
                            for (i in 0 until r) {
                                val raw = floatChunk[i].toDouble() * 32767.0
                                val hp = hpAlpha * (hpPrevY + raw - hpPrevX)
                                hpPrevX = raw
                                hpPrevY = hp
                                workDoubles[i] = hp
                            }
                        }
                        sampleReadCount = r
                    } else {
                        val rBytes = recorder.read(byteChunk, 0, byteChunk.size)
                        if (rBytes > 0) {
                            val rSamples = rBytes / 2
                            var i = 0
                            while (i < rSamples) {
                                val lo = byteChunk[i * 2].toInt() and 0xFF
                                val hi = byteChunk[i * 2 + 1].toInt()
                                val raw = ((hi shl 8) or lo).toDouble()
                                val hp = hpAlpha * (hpPrevY + raw - hpPrevX)
                                hpPrevX = raw
                                hpPrevY = hp
                                workDoubles[i] = hp
                                i++
                            }
                            sampleReadCount = rSamples
                        } else {
                            sampleReadCount = rBytes
                        }
                    }

                    if (sampleReadCount > 0) {
                        if (!isPaused.get()) {
                            capturedSamples += sampleReadCount
                            for (i in 0 until sampleReadCount) {
                                if (kotlin.math.abs(workDoubles[i]) >= 32767) clippedSamples++
                            }
                            val outShorts: ShortArray
                            val outLen: Int
                            if (decimator != null) {
                                outShorts = decimator.process(workDoubles, sampleReadCount)
                                outLen = outShorts.size
                            } else {
                                outShorts = ShortArray(sampleReadCount) { i ->
                                    workDoubles[i].roundToInt().coerceIn(-32768, 32767).toShort()
                                }
                                outLen = sampleReadCount
                            }

                            if (outLen > 0) {
                                var sumSq = 0.0
                                var bIdx = 0
                                for (i in 0 until outLen) {
                                    val s = outShorts[i].toInt()
                                    sumSq += s.toDouble() * s.toDouble()
                                    outBytesBuffer[bIdx++] = (s and 0xFF).toByte()
                                    outBytesBuffer[bIdx++] = ((s ushr 8) and 0xFF).toByte()
                                }
                                fos.write(outBytesBuffer, 0, bIdx)

                                val now = System.currentTimeMillis()
                                if (now - lastAmpEmitMs >= 60L && isCapturing.get()) {
                                    lastAmpEmitMs = now
                                    val rms = sqrt(sumSq / outLen) / 32768.0
                                    onAmplitude((rms * 4.8).coerceIn(0.0, 1.0))
                                }
                            }
                        } else if (isCapturing.get()) {
                            onAmplitude(0.0)
                        }
                    } else if (!isCapturing.get()) {
                        if (decimator != null && capturedSamples > 0 && !isCancelled.get()) {
                            val delay = AudioDspProcessor.FIR_DELAY
                            val tail = decimator.process(DoubleArray(delay), delay)
                            if (tail.isNotEmpty()) {
                                var bIdx = 0
                                for (s in tail) {
                                    val v = s.toInt()
                                    outBytesBuffer[bIdx++] = (v and 0xFF).toByte()
                                    outBytesBuffer[bIdx++] = ((v ushr 8) and 0xFF).toByte()
                                }
                                fos.write(outBytesBuffer, 0, bIdx)
                            }
                        }
                        break
                    } else if (sampleReadCount < 0) {
                        if (isCapturing.get() && !isCancelled.get()) {
                            onError("AUDIO_READ_ERROR")
                        }
                        break
                    }
                }
            }
        } catch (_: Exception) {
            if (isCapturing.get() && !isCancelled.get()) {
                onError("AUDIO_WRITE_ERROR")
            }
        } finally {
            if (context?.applicationInfo?.flags?.and(android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) == android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) {
                android.util.Log.d("SwaramSpeech","inputFrames=$capturedSamples filteredPeaks=$clippedSamples")
            }
        }
    }

    companion object {
        fun computeNormalizedRms(pcmBytes: ByteArray, length: Int): Double {
            val sampleCount = length / 2
            if (sampleCount <= 0) return 0.0
            var sumSq = 0.0
            var i = 0
            while (i + 1 < length) {
                val lo = pcmBytes[i].toInt() and 0xFF
                val hi = pcmBytes[i + 1].toInt()
                val sample = (hi shl 8) or lo
                sumSq += sample.toDouble() * sample.toDouble()
                i += 2
            }
            val rms = sqrt(sumSq / sampleCount) / 32768.0
            return (rms * 4.8).coerceIn(0.0, 1.0)
        }

        /**
         * Post-processes captured PCM16 mono WAV with voiced-frame RMS normalization,
         * soft-knee peak limiting, 15 ms cosine edge fades, and 140 ms comfort silence tail.
         */
        fun postProcessAndFinalizeWav(
            file: File,
            sampleRateHz: Int,
        ): AudioDspProcessor.EnhancementReport {
            if (!file.exists() || file.length() <= 44L) {
                return AudioDspProcessor.EnhancementReport(1.0, 0.0, 0.0, 0)
            }

            var report = AudioDspProcessor.EnhancementReport(1.0, 0.0, 0.0, 0)

            RandomAccessFile(file, "rw").use { raf ->
                val rawDataLen = (raf.length() - 44L).coerceAtLeast(0L)
                if (rawDataLen in 2L..24_000_000L) {
                    val dataBytes = ByteArray(rawDataLen.toInt())
                    raf.seek(44L)
                    raf.readFully(dataBytes)

                    val sampleCount = dataBytes.size / 2
                    val samples = ShortArray(sampleCount)
                    ByteBuffer.wrap(dataBytes).order(ByteOrder.LITTLE_ENDIAN)
                        .asShortBuffer().get(samples)

                    report = AudioDspProcessor.enhancePcm16MonoInPlace(
                        samples = samples,
                        sampleCount = sampleCount,
                        sampleRateHz = sampleRateHz,
                    )

                    ByteBuffer.wrap(dataBytes).order(ByteOrder.LITTLE_ENDIAN)
                        .asShortBuffer().put(samples)
                    raf.seek(44L)
                    raf.write(dataBytes)
                }

                // Append 140 ms clean comfort silence for Deepgram end-of-utterance stability
                val padBytesCount = ((sampleRateHz * 140) / 1000) * 2
                if (padBytesCount > 0 && rawDataLen > 0L) {
                    raf.seek(raf.length())
                    raf.write(ByteArray(padBytesCount))
                }
            }

            finalizeWavHeader(file, sampleRateHz)
            return report
        }

        fun finalizeWavHeader(file: File, sampleRateHz: Int) {
            if (!file.exists() || file.length() < 44L) return
            val totalDataLen = (file.length() - 44L).coerceAtLeast(0L)
            val byteRate = sampleRateHz * 2L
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
