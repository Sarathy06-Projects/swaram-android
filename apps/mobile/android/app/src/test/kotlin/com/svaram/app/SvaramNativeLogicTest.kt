package com.svaram.app

import android.text.InputType
import android.view.inputmethod.EditorInfo
import com.svaram.app.audio.WavAudioRecorder
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.ime.SvaramInputMethodService
import com.svaram.app.language.OutputScriptFormatter
import com.svaram.app.language.SpeechConfigSnapshot
import com.svaram.app.notifications.SwaramNotificationManager
import com.svaram.app.overlay.SvaramOverlayService
import com.svaram.app.permissions.PermissionManager
import com.svaram.app.service.SvaramRecordingService
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SvaramNativeLogicTest {

    @Test
    fun detectsRestrictedPasswordFields() {
        val passwordInfo = EditorInfo().apply {
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        }
        assertTrue(SvaramInputMethodService.isRestrictedInputField(passwordInfo))

        val normalInfo = EditorInfo().apply {
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_NORMAL
        }
        assertFalse(SvaramInputMethodService.isRestrictedInputField(normalInfo))
    }

    @Test
    fun detectsDefaultInputMethodByPackagePrefix() {
        assertTrue(
            PermissionManager.isDefaultInputMethod(
                "com.svaram.app/.ime.SvaramInputMethodService",
                "com.svaram.app",
            ),
        )
        assertFalse(
            PermissionManager.isDefaultInputMethod(
                "com.google.android.inputmethod.latin/com.android.inputmethod.latin.LatinIME",
                "com.svaram.app",
            ),
        )
        assertFalse(PermissionManager.isDefaultInputMethod(null, "com.svaram.app"))
    }

    @Test
    fun computesNormalizedRmsForSilenceAndSignal() {
        val silence = ByteArray(100)
        assertEquals(0.0, WavAudioRecorder.computeNormalizedRms(silence, silence.size), 0.0001)

        val loud = ByteArray(100)
        var i = 0
        while (i + 1 < loud.size) {
            loud[i] = 0x00
            loud[i + 1] = 0x40 // +16384 (~0.5 full scale)
            i += 2
        }
        val amp = WavAudioRecorder.computeNormalizedRms(loud, loud.size)
        assertTrue(amp > 0.5 && amp <= 1.0)
    }

    @Test
    fun nativeOutputPreservesIndicScriptsWithoutTranslation() {
        val tamil = "நான் வீட்டிற்கு செல்கிறேன்."
        val config = SpeechConfigSnapshot(
            recognitionMode = "fixed",
            preferredLanguage = "ta",
            writingStyle = "native",
        )
        assertEquals(tamil, OutputScriptFormatter.format(tamil, config))
    }

    @Test
    fun romanizedOutputPreservesEnglishWordsNumbersAndPunctuationAcrossIndianLanguages() {
        val tamilMixed = OutputScriptFormatter.format(
            "நாளைக்கு meeting 3 PM இருக்கு.",
            SpeechConfigSnapshot(
                recognitionMode = "fixed",
                preferredLanguage = "ta",
                writingStyle = "romanized",
                perLanguageWritingPreferences = mapOf("ta" to "romanized"),
            ),
        )
        assertTrue("Expected English word 'meeting' preserved: $tamilMixed", tamilMixed.contains("meeting"))
        assertTrue("Expected number '3 PM' preserved: $tamilMixed", tamilMixed.contains("3 PM"))
        assertTrue("Expected trailing period preserved: $tamilMixed", tamilMixed.endsWith("."))
        assertFalse("Expected no Tamil glyphs remaining: $tamilMixed", Regex("[\\u0B80-\\u0BFF]").containsMatchIn(tamilMixed))

        val hindiMixed = OutputScriptFormatter.format(
            "कल office में meeting है.",
            SpeechConfigSnapshot(
                recognitionMode = "fixed",
                preferredLanguage = "hi",
                writingStyle = "romanized",
                perLanguageWritingPreferences = mapOf("hi" to "romanized"),
            ),
        )
        assertTrue(hindiMixed.contains("office"))
        assertTrue(hindiMixed.contains("meeting"))
        assertFalse(Regex("[\\u0900-\\u097F]").containsMatchIn(hindiMixed))

        val telugu = OutputScriptFormatter.format(
            "నేను ఇంటికి వెళ్తున్నాను.",
            SpeechConfigSnapshot(
                recognitionMode = "fixed",
                preferredLanguage = "te",
                writingStyle = "romanized",
                perLanguageWritingPreferences = mapOf("te" to "romanized"),
            ),
        )
        assertFalse(Regex("[\\u0C00-\\u0C7F]").containsMatchIn(telugu))

        val kannada = OutputScriptFormatter.format(
            "ನಾನು ಮನೆಗೆ ಹೋಗುತ್ತಿದ್ದೇನೆ.",
            SpeechConfigSnapshot(
                recognitionMode = "fixed",
                preferredLanguage = "kn",
                writingStyle = "romanized",
                perLanguageWritingPreferences = mapOf("kn" to "romanized"),
            ),
        )
        assertFalse(Regex("[\\u0C80-\\u0CFF]").containsMatchIn(kannada))

        val malayalam = OutputScriptFormatter.format(
            "ഞാൻ വീട്ടിലേക്ക് പോകുന്നു.",
            SpeechConfigSnapshot(
                recognitionMode = "fixed",
                preferredLanguage = "ml",
                writingStyle = "romanized",
                perLanguageWritingPreferences = mapOf("ml" to "romanized"),
            ),
        )
        assertFalse(Regex("[\\u0D00-\\u0D7F]").containsMatchIn(malayalam))
    }

    @Test
    fun honorsPerLanguagePreferenceOverrideInFixedMode() {
        val config = SpeechConfigSnapshot(
            recognitionMode = "fixed",
            preferredLanguage = "ta",
            writingStyle = "native",
            perLanguageWritingPreferences = mapOf("ta" to "romanized", "te" to "native"),
        )
        val out = OutputScriptFormatter.format("வணக்கம் team.", config)
        assertTrue(out.contains("team"))
        assertFalse(Regex("[\\u0B80-\\u0BFF]").containsMatchIn(out))
    }

    @Test
    fun resolvesCompactOverlayLanguageBadgesCorrectly() {
        assertEquals("Auto", NativeSessionStore.compactOverlayBadgeFor("auto", null))
        assertEquals("Auto", NativeSessionStore.compactOverlayBadgeFor("auto", "ta"))
        assertEquals("EN", NativeSessionStore.compactOverlayBadgeFor("fixed", "en"))
        assertEquals("தமிழ்", NativeSessionStore.compactOverlayBadgeFor("fixed", "ta"))
        assertEquals("తెలుగు", NativeSessionStore.compactOverlayBadgeFor("fixed", "te"))
        assertEquals("ಕನ್ನಡ", NativeSessionStore.compactOverlayBadgeFor("fixed", "kn"))
        assertEquals("മലയാളം", NativeSessionStore.compactOverlayBadgeFor("fixed", "ml"))
        assertEquals("हिन्दी", NativeSessionStore.compactOverlayBadgeFor("fixed", "hi"))
        assertEquals("中文", NativeSessionStore.compactOverlayBadgeFor("fixed", "zh"))
        assertEquals("日本語", NativeSessionStore.compactOverlayBadgeFor("fixed", "ja"))
        assertEquals("ES", NativeSessionStore.compactOverlayBadgeFor("fixed", "es"))
        assertEquals("DE", NativeSessionStore.compactOverlayBadgeFor("fixed", "de"))
    }

    @Test
    fun formatsMultilingualMixedSpeechByPerLanguageStyle() {
        val mixed = "நாளைக்கு meeting இருக்கு और मैं office में हूँ तथा తెలుగులో మాట్లాడుతున్నాను."
        val formatted = OutputScriptFormatter.format(
            mixed,
            SpeechConfigSnapshot(
                recognitionMode = "auto",
                writingStyle = "native",
                perLanguageWritingPreferences = mapOf(
                    "ta" to "romanized",
                    "te" to "native",
                    "kn" to "native",
                    "ml" to "native",
                    "hi" to "romanized",
                ),
            ),
        )
        assertFalse(Regex("[\\u0B80-\\u0BFF]").containsMatchIn(formatted))
        assertFalse(Regex("[\\u0900-\\u097F]").containsMatchIn(formatted))
        assertTrue(Regex("[\\u0C00-\\u0C7F]").containsMatchIn(formatted))
        assertTrue(formatted.contains("meeting"))
        assertTrue(formatted.contains("office"))
    }

    @Test
    fun detectsCloseTargetDropZoneAccurately() {
        assertTrue(
            SvaramOverlayService.isWithinCloseTarget(
                bubbleCenterX = 540f,
                bubbleCenterY = 2120f,
                closeCenterX = 540f,
                closeCenterY = 2100f,
                hitRadiusPx = 180f,
            ),
        )
        assertFalse(
            SvaramOverlayService.isWithinCloseTarget(
                bubbleCenterX = 120f,
                bubbleCenterY = 400f,
                closeCenterX = 540f,
                closeCenterY = 2100f,
                hitRadiusPx = 180f,
            ),
        )
    }

    @Test
    fun recordingStatusListenerRegistrationAndDurationContract() {
        val observed = mutableListOf<Long>()
        val listener = SvaramRecordingService.StatusListener { status ->
            observed.add(status.durationMs)
        }
        SvaramRecordingService.addListener(listener)
        assertTrue(observed.isEmpty())

        val tickStatus = SvaramRecordingService.ServiceStatus(
            phase = SvaramRecordingService.Phase.RECORDING,
            source = SvaramRecordingService.SOURCE_OVERLAY,
            durationMs = 3250L,
        )
        listener.onRecordingStatusChanged(tickStatus)
        assertEquals(listOf(3250L), observed)

        SvaramRecordingService.removeListener(listener)
    }

    @Test
    fun idleBubbleSizeIsReducedAndSemiTransparent() {
        assertTrue(SvaramOverlayService.IDLE_BUBBLE_SIZE_DP in 42..50)
        assertTrue(SvaramOverlayService.IDLE_BUBBLE_ALPHA in 0.6f..0.85f)
    }

    @Test
    fun exposesNotificationChannelAndOnTheSpotMicContract() {
        assertEquals("swaram_alerts_channel", SwaramNotificationManager.CHANNEL_ALERTS_ID)
        assertEquals(PermissionManager.NotificationStatus.GRANTED.wireValue, "granted")
        assertEquals(PermissionManager.NotificationStatus.DENIED.wireValue, "denied")
        assertEquals(
            PermissionManager.NotificationStatus.PERMANENTLY_DENIED.wireValue,
            "permanently_denied",
        )
        assertEquals(
            "com.svaram.app.action.REQUEST_MIC_FOR_CAPTURE",
            MainActivity.ACTION_REQUEST_MIC_FOR_CAPTURE,
        )
    }

    @Test
    fun defaultsToEnglishAndFormatsOverlayBadgesForAllNova3Languages() {
        assertEquals(listOf("en"), SpeechConfigSnapshot().preferredLanguageHints)
        assertEquals("EN", NativeSessionStore.compactOverlayBadgeFor("fixed", "en"))
        assertEquals("HK", NativeSessionStore.compactOverlayBadgeFor("fixed", "zh-HK"))
        assertEquals("TW", NativeSessionStore.compactOverlayBadgeFor("fixed", "zh-TW"))
        assertEquals("BE", NativeSessionStore.compactOverlayBadgeFor("fixed", "nl-BE"))
        assertEquals("UR", NativeSessionStore.compactOverlayBadgeFor("fixed", "ur"))
    }
}
