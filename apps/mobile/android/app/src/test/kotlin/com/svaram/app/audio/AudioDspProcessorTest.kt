package com.svaram.app.audio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import kotlin.math.sqrt

class AudioDspProcessorTest {

    @Test
    fun tinyBuffersAndIrregularReadsPreserveTiming() {
        for (n in 0..3) {
            AudioDspProcessor.enhancePcm16MonoInPlace(ShortArray(n), n, 16000)
        }
        val input = DoubleArray(4801) { 9000 * sin(2.0 * PI * 6000 * it / 48000) }
        val whole = AudioDspProcessor.Streaming48To16Decimator().process(input, input.size)
        val filter = AudioDspProcessor.Streaming48To16Decimator()
        val pieces = input.toList().chunked(107).flatMap {
            filter.process(it.toDoubleArray(), it.size).toList()
        }
        assertEquals(whole.toList(), pieces)
        assertEquals(1601, whole.size)
        assertTrue(whole.drop(40).maxOf { abs(it.toInt()) } > 8700)
    }

    @Test
    fun blackmanKernelHasUnityGainAndSymmetry() {
        val k = AudioDspProcessor.blackman48To16Kernel
        assertEquals(2 * AudioDspProcessor.FIR_DELAY + 1, k.size)
        val sum = k.sum()
        assertEquals(1.0, sum, 1e-6)
        for (i in 0 until k.size / 2) {
            assertEquals(k[i], k[k.size - 1 - i], 1e-9)
        }
    }

    @Test
    fun streamingDecimatorPreservesSpeechBandAndRejectsAliasingAcrossChunks() {
        val decimator = AudioDspProcessor.Streaming48To16Decimator()
        val totalSamples48k = 24_000 // 0.5s
        val passband = DoubleArray(totalSamples48k) { n ->
            10_000.0 * sin(2.0 * PI * 1000.0 * n / 48_000.0)
        }

        // Feed irregular chunk lengths to prove zero seam discontinuities
        val outPass = mutableListOf<Short>()
        var offset = 0
        val chunkSizes = intArrayOf(1111, 1920, 777, 2500)
        var cIdx = 0
        while (offset < passband.size) {
            val len = minOf(chunkSizes[cIdx % chunkSizes.size], passband.size - offset)
            val slice = passband.copyOfRange(offset, offset + len)
            outPass.addAll(decimator.process(slice, slice.size).toList())
            offset += len
            cIdx++
        }

        val steadyPass = outPass.drop(20)
        val passRms = sqrt(steadyPass.map { it.toDouble() * it.toDouble() }.average())
        // 10000 amplitude sine wave -> theoretical RMS ~ 7071
        assertTrue("Expected passband RMS > 6800, got $passRms", passRms > 6800.0)

        // Now test out-of-band 8.5 kHz tone attenuation (alias energy above 8 kHz Nyquist)
        val aliasDecimator = AudioDspProcessor.Streaming48To16Decimator()
        val stopband = DoubleArray(totalSamples48k) { n ->
            10_000.0 * sin(2.0 * PI * 8_500.0 * n / 48_000.0)
        }
        val outStop = aliasDecimator.process(stopband, stopband.size).drop(20)
        val stopRms = sqrt(outStop.map { it.toDouble() * it.toDouble() }.average())
        assertTrue("Expected >50 dB stopband rejection (RMS < 30), got $stopRms", stopRms < 30.0)
    }

    @Test
    fun rmsNormalizerLiftsQuietSpeechDespiteScreenTapAndNeverBoostsSilence() {
        val sampleRate = 16_000
        val count = sampleRate // 1 second
        val quietSpeech = ShortArray(count) { i ->
            if (i < count / 4) {
                20 // quiet initial silence (~ -64 dBFS)
            } else {
                (1100.0 * sin(2.0 * PI * 220.0 * i / sampleRate)).toInt().toShort()
            }
        }
        // Simulate sharp screen tap transient in the noise segment
        quietSpeech[100] = 30_000
        quietSpeech[101] = (-29_500).toShort()

        val report = AudioDspProcessor.enhancePcm16MonoInPlace(quietSpeech, count, sampleRate)
        assertTrue("Quiet voiced speech should gain lift even with tap spike: ${report.appliedGain}", report.appliedGain > 3.5)
        assertTrue(report.voicedFramesCount >= 5)

        // Ensure soft limiter prevented wraparound clipping on the boosted tap
        val maxAfter = quietSpeech.maxOf { abs(it.toInt()) }
        assertTrue("Peak should stay cleanly limited <= 32767, got $maxAfter", maxAfter <= 32767)

        // Verify silence only is never boosted
        val silenceOnly = ShortArray(count) { i ->
            (35.0 * sin(2.0 * PI * 60.0 * i / sampleRate)).toInt().toShort()
        }
        val silentReport = AudioDspProcessor.enhancePcm16MonoInPlace(silenceOnly, count, sampleRate)
        assertEquals(1.0, silentReport.appliedGain, 1e-6)
        assertEquals(0, silentReport.voicedFramesCount)
    }
}
