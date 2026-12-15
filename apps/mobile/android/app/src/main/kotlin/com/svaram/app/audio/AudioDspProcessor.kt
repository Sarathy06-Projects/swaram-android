package com.svaram.app.audio

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Pure-Kotlin speech-clarity DSP engine designed specifically for neural ASR (Deepgram Nova-3):
 * - 25-tap Blackman-windowed linear-phase low-pass FIR decimator (48 kHz -> 16 kHz) eliminating
 *   AudioFlinger resampling aliasing above 7.2 kHz while keeping fast 32 KB/sec WAV upload size.
 * - Voiced-frame 85th-percentile RMS calibration (immune to button taps & desk thumps).
 * - Transparent soft-knee peak limiter (linear 1:1 below -2.2 dBFS; zero hard clipping).
 * - Noise-floor ceiling guard so stationary background hum is never over-amplified.
 * - 15 ms cosine fade-in and fade-out ramps eliminating capture switch clicks.
 */
object AudioDspProcessor {

    private const val FIR_TAPS = 25
    private const val FIR_CUTOFF_NORM = 0.15 // 7,200 Hz @ 48,000 Hz
    private const val TARGET_VOICED_RMS = 4200.0 // ~ -17.8 dBFS optimal conversational level
    private const val MAX_SAFE_RMS = 8500.0 // Gentle attenuation threshold for loud close mic
    private const val MAX_NOISE_FLOOR_AFTER_GAIN = 1200.0 // Cap room noise <= ~ -28.7 dBFS
    private const val SOFT_CLIP_THRESHOLD = 25_559.0 // 0.78 * 32767 (-2.16 dBFS)
    private const val HARD_CEILING = 32_500.0

    val blackman48To16Kernel: DoubleArray = buildBlackmanLowPassKernel(FIR_TAPS, FIR_CUTOFF_NORM)

    data class EnhancementReport(
        val appliedGain: Double,
        val voicedRmsBefore: Double,
        val noiseFloorBefore: Double,
        val voicedFramesCount: Int,
    )

    fun buildBlackmanLowPassKernel(taps: Int, cutoffNorm: Double): DoubleArray {
        val mid = taps / 2
        val kernel = DoubleArray(taps)
        var sum = 0.0
        for (n in 0 until taps) {
            val k = n - mid
            val sinc = if (k == 0) {
                2.0 * cutoffNorm
            } else {
                sin(2.0 * PI * cutoffNorm * k) / (PI * k)
            }
            val window = 0.42 - 0.5 * cos(2.0 * PI * n / (taps - 1)) +
                0.08 * cos(4.0 * PI * n / (taps - 1))
            val value = sinc * window
            kernel[n] = value
            sum += value
        }
        if (sum != 0.0) {
            for (n in 0 until taps) {
                kernel[n] /= sum
            }
        }
        return kernel
    }

    /**
     * Stateful streaming decimator converting continuous 48 kHz mono float samples
     * into anti-aliased 16 kHz PCM16 normalized floats without seam clicks across chunks.
     */
    class Streaming48To16Decimator {
        private val history = DoubleArray(FIR_TAPS - 1)
        private var phase = 0
        private val combined = DoubleArray(16_384)

        fun process(input48k: DoubleArray, inputLength: Int): ShortArray {
            if (inputLength <= 0) return ShortArray(0)
            val histLen = history.size
            val totalLen = histLen + inputLength
            val work = if (totalLen <= combined.size) combined else DoubleArray(totalLen)
            System.arraycopy(history, 0, work, 0, histLen)
            System.arraycopy(input48k, 0, work, histLen, inputLength)

            val outList = ShortArray((inputLength + 2) / 3)
            var outCount = 0
            var pos = histLen + phase
            val centerOffset = FIR_TAPS / 2
            val maxValidPos = totalLen - 1 - centerOffset

            // Process positions where lookahead fits inside current buffer (center-aligned at pos - centerOffset)
            var idx = pos
            while (idx <= totalLen - 1) {
                val tapCenter = idx - centerOffset
                if (tapCenter - centerOffset < 0 || tapCenter + centerOffset >= totalLen) {
                    break
                }
                var acc = 0.0
                val base = tapCenter - centerOffset
                for (t in 0 until FIR_TAPS) {
                    acc += work[base + t] * blackman48To16Kernel[t]
                }
                if (outCount < outList.size) {
                    outList[outCount++] = acc.roundToInt().coerceIn(-32768, 32767).toShort()
                }
                idx += 3
            }

            phase = idx - totalLen
            val copyStart = (totalLen - histLen).coerceAtLeast(0)
            val copyLen = (totalLen - copyStart).coerceAtMost(histLen)
            if (copyLen < histLen) {
                history.fill(0.0)
            }
            System.arraycopy(work, copyStart, history, histLen - copyLen, copyLen)

            return if (outCount == outList.size) outList else outList.copyOf(outCount)
        }
    }

    /**
     * Enhances a captured mono PCM16 speech buffer in-place using voiced-frame RMS calibration,
     * transparent soft-knee limiting, and smooth edge fades.
     */
    fun enhancePcm16MonoInPlace(
        samples: ShortArray,
        sampleCount: Int,
        sampleRateHz: Int,
    ): EnhancementReport {
        val count = sampleCount.coerceIn(0, samples.size)
        if (count == 0) {
            return EnhancementReport(1.0, 0.0, 0.0, 0)
        }

        // Smooth 15ms cosine fade-in / fade-out first so switch transients never skew frame stats
        val fadeSamples = ((sampleRateHz * 15) / 1000).coerceIn(1, count / 4)
        for (i in 0 until fadeSamples) {
            val wIn = 0.5 * (1.0 - cos(PI * i / fadeSamples))
            samples[i] = (samples[i] * wIn).roundToInt().coerceIn(-32768, 32767).toShort()

            val tailIdx = count - 1 - i
            val wOut = 0.5 * (1.0 - cos(PI * i / fadeSamples))
            samples[tailIdx] = (samples[tailIdx] * wOut).roundToInt().coerceIn(-32768, 32767).toShort()
        }

        val frameSize = ((sampleRateHz * 25) / 1000).coerceAtLeast(160) // 25ms frames
        val frameRmsList = ArrayList<Double>(count / frameSize + 1)
        var offset = 0
        while (offset < count) {
            val end = minOf(offset + frameSize, count)
            var sumSq = 0.0
            for (i in offset until end) {
                val s = samples[i].toDouble()
                sumSq += s * s
            }
            val n = end - offset
            if (n >= frameSize / 2) {
                val rms = sqrt(sumSq / n)
                if (rms > 1.0) {
                    frameRmsList.add(rms)
                }
            }
            offset = end
        }

        if (frameRmsList.size < 2) {
            return EnhancementReport(1.0, frameRmsList.firstOrNull() ?: 0.0, 0.0, 0)
        }

        val sortedAll = frameRmsList.sorted()
        val noiseIdx = ((sortedAll.size - 1) * 0.15).roundToInt().coerceIn(0, sortedAll.size - 1)
        val noiseFloor = sortedAll[noiseIdx]
        val voicedThreshold = maxOf(noiseFloor * 1.85, 130.0)
        val voicedFrames = sortedAll.filter { it >= voicedThreshold }

        if (voicedFrames.isEmpty()) {
            // Pure ambient silence — never boost room noise floor
            return EnhancementReport(1.0, 0.0, noiseFloor, 0)
        }

        val voicedIdx = ((voicedFrames.size - 1) * 0.85).roundToInt().coerceIn(0, voicedFrames.size - 1)
        val voicedRms85 = voicedFrames[voicedIdx]

        var gain = when {
            voicedRms85 < TARGET_VOICED_RMS -> (TARGET_VOICED_RMS / voicedRms85).coerceIn(1.0, 5.0)
            voicedRms85 > MAX_SAFE_RMS -> (7500.0 / voicedRms85).coerceIn(0.45, 1.0)
            else -> 1.0
        }

        if (gain > 1.0 && noiseFloor > 1.0) {
            val maxGainByNoise = (MAX_NOISE_FLOOR_AFTER_GAIN / noiseFloor).coerceAtLeast(1.0)
            gain = minOf(gain, maxGainByNoise)
        }

        if (abs(gain - 1.0) < 0.04) {
            gain = 1.0
        }

        if (gain != 1.0) {
            val headroom = HARD_CEILING - SOFT_CLIP_THRESHOLD
            for (i in 0 until count) {
                val scaled = samples[i].toDouble() * gain
                val limited = softLimitSample(scaled, headroom)
                samples[i] = limited.roundToInt().coerceIn(-32768, 32767).toShort()
            }
        }

        return EnhancementReport(
            appliedGain = gain,
            voicedRmsBefore = voicedRms85,
            noiseFloorBefore = noiseFloor,
            voicedFramesCount = voicedFrames.size,
        )
    }

    private fun softLimitSample(x: Double, headroom: Double): Double {
        val ax = abs(x)
        if (ax <= SOFT_CLIP_THRESHOLD) return x
        val excess = ax - SOFT_CLIP_THRESHOLD
        val compressed = SOFT_CLIP_THRESHOLD + (headroom * excess) / (headroom + excess)
        return if (x >= 0.0) compressed else -compressed
    }
}
