package com.svaram.app.audio

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.NoiseSuppressor
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Explicit, user-initiated mono 16-bit PCM WAV recorder using Android AudioRecord.
 * Enhances speech recognition accuracy across all languages with:
 * - Hardware NoiseSuppressor when available on device
 * - Zero-phase DC/rumble high-pass filtering (~65 Hz)
 * - Tail-syllable grace flush & full kernel ring-buffer drain on stop()
 * - Safe bounded gain lift for distant quiet speech (zero clipping, never amplifies silence)
 * - 120ms trailing comfort silence so Deepgram preserves word-final consonants
 */
class WavAudioRecorder(
    private val preferredSampleRateHz: Int = 16_000,
) {
    private val isRecording = AtomicBoolean(false)
    private val isCapturing = AtomicBoolean(false)
    private val isPaused = AtomicBoolean(false)
    private val isCancelled = AtomicBoolean(false)
    private val peakSampleAbs = AtomicInteger(0)

    private var activeSampleRateHz: Int = preferredSampleRateHz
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
        isCapturing.set(true)
        isPaused.set(false)
        isCancelled.set(false)
        peakSampleAbs.set(0)
        accumulatedMs = 0L
        segmentStartMs = 0L

        val initialized = createInitializedAudioRecord()
        if (initialized == null) {
            isCapturing.set(false)
            isRecording.set(false)
            onError("AUDIO_RECORD_INIT_FAILED")
            return
        }

        val (recorder, rateHz, bufferSize) = initialized
        activeSampleRateHz = rateHz
        outputFile = targetFile
        audioRecord = recorder
        noiseSuppressor = try {
            if (NoiseSuppressor.isAvailable()) {
                NoiseSuppressor.create(recorder.audioSessionId)?.apply {
                    enabled = true
                }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
        segmentStartMs = System.currentTimeMillis()

        try {
            recorder.startRecording()
        } catch (_: Exception) {
            releaseNoiseSuppressor()
            recorder.release()
            audioRecord = null
            isCapturing.set(false)
            isRecording.set(false)
            onError("AUDIO_RECORD_START_FAILED")
            return
        }

        val readChunkBytes = ((rateHz / 25) * 2).coerceIn(1024, 4096) // ~40ms frame
        workerThread = Thread({
            writeWavStream(recorder, targetFile, minOf(readChunkBytes, bufferSize), onAmplitude, onError)
        }, "SvaramWavRecorder").apply { start() }
    }

    @SuppressLint("MissingPermission")
    private fun createInitializedAudioRecord(): Triple<AudioRecord, Int, Int>? {
        val candidateRates = intArrayOf(preferredSampleRateHz, 48_000, 44_100).distinct()
        val sources = intArrayOf(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC,
        )

        for (rateHz in candidateRates) {
            val minBuf = AudioRecord.getMinBufferSize(
                rateHz,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBuf == AudioRecord.ERROR || minBuf == AudioRecord.ERROR_BAD_VALUE) {
                continue
            }
            val bufferSize = maxOf(minBuf * 3, 16_384)
            for (source in sources) {
                val candidate = try {
                    AudioRecord(
                        source,
                        rateHz,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        bufferSize,
                    )
                } catch (_: Exception) {
                    null
                }
                if (candidate != null && candidate.state == AudioRecord.STATE_INITIALIZED) {
                    return Triple(candidate, rateHz, bufferSize)
                }
                candidate?.release()
            }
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
            // Brief tail capture grace so the final syllable isn't cut off at button tap.
            try {
                Thread.sleep(90L)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }

        isPaused.set(false)
        isCapturing.set(false)
        segmentStartMs = 0L

        releaseHardwareAndJoin()
        isRecording.set(false)

        val file = outputFile
        outputFile = null
        if (file == null || isCancelled.get()) {
            file?.delete()
            return null
        }

        postProcessAndFinalizeWav(file, activeSampleRateHz, peakSampleAbs.get())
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
            // Ignore release failures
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
            workerThread?.join(750)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        releaseNoiseSuppressor()
        audioRecord?.release()
        audioRecord = null
        workerThread = null
    }

    private fun writeWavStream(
        recorder: AudioRecord,
        targetFile: File,
        chunkSize: Int,
        onAmplitude: (Double) -> Unit,
        onError: (String) -> Unit,
    ) {
        val buffer = ByteArray(chunkSize)
        var lastAmpEmitMs = 0L
        var hpPrevX = 0.0
        var hpPrevY = 0.0
        val hpAlpha = 0.985 // ~65 Hz high-pass cutoff @ 16kHz strips DC offset & rumble

        try {
            FileOutputStream(targetFile).use { fos ->
                fos.write(ByteArray(44))
                while (!isCancelled.get()) {
                    val read = recorder.read(buffer, 0, buffer.size)
                    if (read > 0) {
                        if (!isPaused.get()) {
                            var localPeak = 0
                            var sumSq = 0.0
                            val sampleCount = read / 2
                            var i = 0
                            while (i + 1 < read) {
                                val lo = buffer[i].toInt() and 0xFF
                                val hi = buffer[i + 1].toInt()
                                val raw = ((hi shl 8) or lo).toDouble()
                                val filtered = hpAlpha * (hpPrevY + raw - hpPrevX)
                                hpPrevX = raw
                                hpPrevY = filtered

                                val sample = filtered.roundToInt().coerceIn(-32768, 32767)
                                buffer[i] = (sample and 0xFF).toByte()
                                buffer[i + 1] = ((sample ushr 8) and 0xFF).toByte()

                                val a = abs(sample)
                                if (a > localPeak) localPeak = a
                                sumSq += sample.toDouble() * sample.toDouble()
                                i += 2
                            }

                            var curPeak = peakSampleAbs.get()
                            while (localPeak > curPeak && !peakSampleAbs.compareAndSet(curPeak, localPeak)) {
                                curPeak = peakSampleAbs.get()
                            }

                            fos.write(buffer, 0, read)
                            val now = System.currentTimeMillis()
                            if (now - lastAmpEmitMs >= 65L && isCapturing.get()) {
                                lastAmpEmitMs = now
                                val rms = if (sampleCount > 0) sqrt(sumSq / sampleCount) / 32768.0 else 0.0
                                onAmplitude((rms * 4.5).coerceIn(0.0, 1.0))
                            }
                        } else if (isCapturing.get()) {
                            onAmplitude(0.0)
                        }
                    } else if (read == 0 && !isCapturing.get()) {
                        // Hardware ring buffer completely drained after stop()
                        break
                    } else if (read < 0) {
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
            return (rms * 4.5).coerceIn(0.0, 1.0)
        }

        /**
         * Applies safe bounded gain lift only for quiet speech (never boosts pure silence or clips),
         * appends 120ms of trailing zero silence for clean end-of-utterance decoding,
         * and writes the final RIFF/WAVE header.
         */
        fun postProcessAndFinalizeWav(file: File, sampleRateHz: Int, peakAbs: Int) {
            if (!file.exists() || file.length() <= 44L) return

            val gain = if (peakAbs in 240..5500) {
                minOf(3.2, 21000.0 / peakAbs)
            } else {
                1.0
            }

            RandomAccessFile(file, "rw").use { raf ->
                val rawDataLen = (raf.length() - 44L).coerceAtLeast(0L)
                if (gain > 1.05 && rawDataLen > 0L) {
                    val buf = ByteArray(16_384)
                    var offset = 44L
                    while (offset < 44L + rawDataLen) {
                        raf.seek(offset)
                        val read = raf.read(buf)
                        if (read <= 0) break
                        var i = 0
                        while (i + 1 < read) {
                            val lo = buf[i].toInt() and 0xFF
                            val hi = buf[i + 1].toInt()
                            val sample = (hi shl 8) or lo
                            val boosted = (sample * gain).roundToInt().coerceIn(-32768, 32767)
                            buf[i] = (boosted and 0xFF).toByte()
                            buf[i + 1] = ((boosted ushr 8) and 0xFF).toByte()
                            i += 2
                        }
                        raf.seek(offset)
                        raf.write(buf, 0, read)
                        offset += read
                    }
                }

                // 120ms comfort silence tail (16-bit mono = 2 bytes/sample)
                val padBytesCount = ((sampleRateHz * 120) / 1000) * 2
                if (padBytesCount > 0 && rawDataLen > 0L) {
                    raf.seek(raf.length())
                    raf.write(ByteArray(padBytesCount))
                }
            }

            finalizeWavHeader(file, sampleRateHz)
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
