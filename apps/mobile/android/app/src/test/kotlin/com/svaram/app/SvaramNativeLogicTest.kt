package com.svaram.app

import com.svaram.app.accessibility.AccessibilityTextInserter
import com.svaram.app.accessibility.AssistantState
import com.svaram.app.accessibility.AssistantStateMachine
import com.svaram.app.accessibility.InputTargetInspector
import com.svaram.app.accessibility.InputTargetMetadata
import com.svaram.app.accessibility.TargetEligibilityReason
import com.svaram.app.audio.WavAudioRecorder
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.language.OutputScriptFormatter
import com.svaram.app.language.MixedSpeech
import com.svaram.app.language.SpeechConfigSnapshot
import com.svaram.app.network.NativeTranscriptionClient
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
    fun englishMixingPreservesThePrimaryLanguageAndRecognizedWords() {
        for (code in listOf("ta", "kn", "te", "ml", "ur", "hi", "fr", "de", "zh-HK")) {
            val prefs = SpeechConfigSnapshot(
                recognitionMode = "auto", preferredLanguage = null, preferredLanguageHints = listOf(code),
            )
            assertEquals(null, prefs.requestLanguage)
            assertEquals(listOf(code), prefs.recognitionLanguages)
            assertTrue(prefs.copy(preferredLanguageHints = listOf(code,"en")).mixEnglish)
            assertFalse(prefs.copy(codeSwitchEnglish = false).mixEnglish)
        }
        val ta = SpeechConfigSnapshot(
            preferredLanguage = "ta", writingStyle = "romanized",
            perLanguageWritingPreferences = mapOf("ta" to "romanized"),
        )
        assertEquals("Naan tomorrow office poganum.", OutputScriptFormatter.format("நான் tomorrow office போகணும்.", ta))
        val result = MixedSpeech.prepare("நாளைக்கு morning 10 AM meeting இருக்கு.", ta, listOf("ta"))
        assertEquals("Naalaikku morning 10 AM meeting irukku.", result.first)
        assertEquals(listOf("ta", "en"), result.second)
        assertEquals(listOf("ta"), MixedSpeech.prepare("நாளைக்கு இருக்கு.", ta, listOf("ta")).second)
        val ml = SpeechConfigSnapshot(preferredLanguage = "ml")
        assertEquals("നാളെ മീറ്റിംഗ് ഉണ്ട്", MixedSpeech.prepare("നാളെ മീറ്റിംഗ് ഉണ്ട്", ml, listOf("ml")).first)
    }

    @Test
    fun tamilEnglishSpellingsAreRestoredBeforeRomanization() {
        val raw = "நாளைக்கு மார்னிங் மீட்டிங் இருக்கு."
        val mixed = SpeechConfigSnapshot(recognitionMode = "auto", preferredLanguageHints = listOf("ta", "en"))
        assertEquals("நாளைக்கு morning meeting இருக்கு.", MixedSpeech.prepare(raw, mixed, listOf("ta")).first)
        val roman = mixed.copy(perLanguageWritingPreferences = mapOf("ta" to "romanized"))
        assertEquals("Naalaikku morning meeting irukku.", MixedSpeech.prepare(raw, roman, listOf("ta")).first)
        assertEquals(raw, MixedSpeech.prepare(raw, mixed.copy(preferredLanguageHints = listOf("ta")), listOf("ta")).first)
        val unchanged = "கால் மீட்டிங்கில் மீட்டிங்2"
        assertEquals("கால் meeting-இல் மீட்டிங்2", MixedSpeech.prepare(unchanged, mixed, listOf("ta")).first)
        val repeated = "நாளைக்கு மார்னிங் ஆஃபீஸ் இருக்கு ஆஃபீஸ் போகணும்"
        assertEquals("நாளைக்கு morning office இருக்கு office போகணும்", MixedSpeech.prepare(repeated, mixed, listOf("ta")).first)
        assertEquals("Naalaikku morning office irukku office poganum", MixedSpeech.prepare(repeated, roman, listOf("ta")).first)
        assertEquals("Team-kitta office-il English-la", MixedSpeech.prepare("டீம்கிட்ட ஆபீஸில் இங்கிலீஷ்ல", roman, listOf("ta")).first)
        assertEquals("Morning meeting", MixedSpeech.prepare("மோர்னிங் மீட்டின்", mixed, listOf("ta")).first)
        assertTrue("office" in mixed.recognitionKeyterms)
        assertEquals(roman.recognitionKeyterms, mixed.recognitionKeyterms)
        assertTrue(mixed.copy(preferredLanguageHints=listOf("hi", "en")).recognitionKeyterms.isEmpty())
        assertEquals("Office", mixed.copy(customKeyterms=listOf("Office")).recognitionKeyterms.first())
    }

    @Test
    fun publicCorpusMatchesFlutterOutput() {
        val dirs = System.getenv("SWARAM_REPLAY_DIRS")
        org.junit.Assume.assumeTrue(!dirs.isNullOrBlank())
        for (dir in dirs!!.split(java.io.File.pathSeparator)) {
            val lines = java.io.File(dir, "android.tsv").readLines()
            assertTrue(lines.isNotEmpty())
            for (line in lines) {
                val (id, lang, raw, native, romanized) = line.split('\t')
                fun decode(value: String) = String(java.util.Base64.getDecoder().decode(value), Charsets.UTF_8)
                for ((style, expected) in mapOf("native" to native, "romanized" to romanized)) {
                    val snapshot = SpeechConfigSnapshot(
                        recognitionMode = if (lang == "ml") "fixed" else "auto",
                        preferredLanguage = if (lang == "ml") lang else null,
                        preferredLanguageHints = listOf(lang, "en"),
                        perLanguageWritingPreferences = mapOf(lang to style),
                    )
                    val output = MixedSpeech.prepare(decode(raw), snapshot, emptyList()).first
                    assertEquals("$id $style", decode(expected), output)
                }
            }
        }
    }

    @Test
    fun uploadRequiresTheDeepgramListenEndpoint() {
        val config = SpeechConfigSnapshot(recognitionMode = "auto", preferredLanguageHints = listOf("ta","en"))
        val url = "https://api.deepgram.com/v1/listen?model=nova-3&language=multi"
        assertTrue(NativeTranscriptionClient.matchesGrant("$url&language_hint=ta&language_hint=en",config))
        assertFalse(NativeTranscriptionClient.matchesGrant("$url&language_hint=ta,en",config))
        assertFalse(NativeTranscriptionClient.matchesGrant(url.replace("multi", "ta"),config))
        assertTrue(NativeTranscriptionClient.isDeepgramUploadUrl("https://api.deepgram.com/v1/listen?model=nova-3"))
        assertFalse(NativeTranscriptionClient.isDeepgramUploadUrl("https://example.invalid/v1/listen"))
        assertFalse(NativeTranscriptionClient.isDeepgramUploadUrl("http://api.deepgram.com/v1/listen"))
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
        val defaultSnap = SpeechConfigSnapshot()
        assertEquals("fixed", defaultSnap.recognitionMode)
        assertEquals("en", defaultSnap.preferredLanguage)
        assertEquals(listOf("en"), defaultSnap.preferredLanguageHints)
        assertEquals("EN", NativeSessionStore.compactOverlayBadgeFor("fixed", "en"))
        assertEquals("HK", NativeSessionStore.compactOverlayBadgeFor("fixed", "zh-HK"))
        assertEquals("TW", NativeSessionStore.compactOverlayBadgeFor("fixed", "zh-TW"))
        assertEquals("BE", NativeSessionStore.compactOverlayBadgeFor("fixed", "nl-BE"))
        assertEquals("UR", NativeSessionStore.compactOverlayBadgeFor("fixed", "ur"))
    }

    @Test
    fun recordingHeaderRejectsTruncation() {
        val file = java.io.File.createTempFile("swaram", ".wav")
        try {
            file.writeBytes(ByteArray(32044))
            com.svaram.app.audio.WavAudioRecorder.finalizeWavHeader(file, 16000)
            assertEquals(1.0, com.svaram.app.audio.RecordingHeader.read(file)?.seconds)
            file.writeBytes(file.readBytes().copyOf(100))
            assertEquals(null, com.svaram.app.audio.RecordingHeader.read(file))
        } finally { file.delete() }
    }

    @Test
    fun inputTargetInspectorRejectsPasswordsSelfAndNonEditableFields() {
        assertEquals(
            TargetEligibilityReason.ELIGIBLE,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.whatsapp",
                ownPackageName = "com.svaram.app",
                isEditable = true,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 0x00000001,
                boundsWidth = 600,
                boundsHeight = 90,
            ),
        )
        assertEquals(
            TargetEligibilityReason.SELF_PACKAGE,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.svaram.app",
                ownPackageName = "com.svaram.app",
                isEditable = true,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 1,
                boundsWidth = 600,
                boundsHeight = 90,
            ),
        )
        assertEquals(
            TargetEligibilityReason.PASSWORD_OR_PIN,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.chrome.dev",
                ownPackageName = "com.svaram.app",
                isEditable = true,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = true,
                inputType = 1,
                boundsWidth = 400,
                boundsHeight = 60,
            ),
        )
        // Number password / PIN (TYPE_CLASS_NUMBER | TYPE_NUMBER_VARIATION_PASSWORD = 0x12)
        assertEquals(
            TargetEligibilityReason.PASSWORD_OR_PIN,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.bank.app",
                ownPackageName = "com.svaram.app",
                isEditable = true,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 0x00000012,
                boundsWidth = 400,
                boundsHeight = 60,
            ),
        )
        // Web password (TYPE_CLASS_TEXT | TYPE_TEXT_VARIATION_WEB_PASSWORD = 0xE1)
        assertEquals(
            TargetEligibilityReason.PASSWORD_OR_PIN,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.android.chrome",
                ownPackageName = "com.svaram.app",
                isEditable = true,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 0x000000E1,
                boundsWidth = 400,
                boundsHeight = 60,
            ),
        )
        assertEquals(
            TargetEligibilityReason.NOT_EDITABLE,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.whatsapp",
                ownPackageName = "com.svaram.app",
                isEditable = false,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 0,
                boundsWidth = 400,
                boundsHeight = 60,
            ),
        )
    }

    @Test
    fun accessibilityTextInserterSplicesCursorHintAndSelectionCorrectly() {
        // Hint text must be replaced completely rather than kept alongside dictation
        val fromHint = AccessibilityTextInserter.computeTextInsertion(
            existingText = "Message",
            isShowingHintText = true,
            selectionStart = 0,
            selectionEnd = 0,
            dictatedText = "Hello everyone",
        )
        assertEquals("Hello everyone", fromHint.updatedText)
        assertEquals(14, fromHint.cursorIndex)

        // Mid-sentence insertion restores cursor right after inserted span
        val midSentence = AccessibilityTextInserter.computeTextInsertion(
            existingText = "Meet me tomorrow",
            isShowingHintText = false,
            selectionStart = 7,
            selectionEnd = 7,
            dictatedText = "here",
        )
        assertEquals("Meet me here tomorrow", midSentence.updatedText)
        assertEquals(12, midSentence.cursorIndex)

        // Replace highlighted selection cleanly
        val replaceSel = AccessibilityTextInserter.computeTextInsertion(
            existingText = "Send foo today.",
            isShowingHintText = false,
            selectionStart = 5,
            selectionEnd = 8,
            dictatedText = "the invoice",
        )
        assertEquals("Send the invoice today.", replaceSel.updatedText)
        assertEquals(16, replaceSel.cursorIndex)

        // Clamp max length safely
        val clamped = AccessibilityTextInserter.computeTextInsertion(
            existingText = "Hi",
            isShowingHintText = false,
            selectionStart = 2,
            selectionEnd = 2,
            dictatedText = "there friend",
            maxTextLength = 8,
        )
        assertEquals(8, clamped.updatedText.length)
        assertEquals(8, clamped.cursorIndex)
    }

    @Test
    fun assistantStateMachineFollowsDeterministicLifecycleTransitions() {
        val sm = AssistantStateMachine()
        val target = InputTargetMetadata(
            sessionKey = "com.whatsapp|1|entry|0,100",
            packageName = "com.whatsapp",
            windowId = 1,
            className = "android.widget.EditText",
            inputType = 1,
            boundsLeft = 20,
            boundsTop = 500,
            boundsRight = 900,
            boundsBottom = 600,
            isEditable = true,
            isEnabled = true,
            isVisibleToUser = true,
            isPassword = false,
            isFocused = true,
            supportsSetText = true,
            maxTextLength = -1,
        )

        val focusOnly = sm.onContextChanged(
            autoBubbleEnabled = true,
            target = target,
            keyboardVisible = false,
            imeTopY = 0,
        )
        assertEquals(AssistantState.INPUT_DETECTED, focusOnly.current)
        assertFalse(focusOnly.shouldShowBubble)

        val ready = sm.onContextChanged(
            autoBubbleEnabled = true,
            target = target,
            keyboardVisible = true,
            imeTopY = 1280,
        )
        assertEquals(AssistantState.READY, ready.current)
        assertTrue(ready.shouldShowBubble)

        assertEquals(AssistantState.RECORDING, sm.onRecordingStarted())
        assertEquals(AssistantState.PROCESSING, sm.onProcessingStarted())
        assertEquals(AssistantState.INSERTING, sm.onInsertionStarted())
        assertEquals(AssistantState.SUCCESS, sm.onInsertionSucceeded())

        val settled = sm.onResultSettled(autoBubbleEnabled = true)
        assertEquals(AssistantState.READY, settled.current)

        val dismissed = sm.onContextChanged(
            autoBubbleEnabled = true,
            target = target,
            keyboardVisible = false,
            imeTopY = 0,
        )
        assertEquals(AssistantState.INPUT_DETECTED, dismissed.current)
        assertTrue(dismissed.shouldHideBubble)

        val reopened = sm.onContextChanged(
            autoBubbleEnabled = true,
            target = target,
            keyboardVisible = true,
            imeTopY = 1280,
        )
        assertEquals(AssistantState.READY, reopened.current)
        assertTrue(reopened.shouldShowBubble)

        val lostAll = sm.onContextChanged(
            autoBubbleEnabled = true,
            target = null,
            keyboardVisible = false,
            imeTopY = 0,
        )
        assertEquals(AssistantState.HIDDEN, lostAll.current)
        assertTrue(lostAll.shouldHideBubble)

        sm.onRecordingStarted()
        val off = sm.onScreenOff()
        assertEquals(AssistantState.HIDDEN, off.current)
        assertTrue(off.shouldHideBubble)
    }

    @Test
    fun evaluatesImeWindowBoundsAcrossDockedOverhangAndFullscreenContainers() {
        // Normal docked Gboard
        val docked = InputTargetInspector.evaluateImeWindowBounds(
            imeLeft = 0,
            imeTop = 1480,
            imeRight = 1080,
            imeBottom = 2400,
            realScreenWidthPx = 1080,
            realScreenHeightPx = 2400,
            minImeHeightPx = 120,
        )
        assertTrue(docked.first)
        assertEquals(1480, docked.second)

        // Edge/nav-bar docked IME near bottom edge
        val edgeIme = InputTargetInspector.evaluateImeWindowBounds(
            imeLeft = 0,
            imeTop = 2250,
            imeRight = 1080,
            imeBottom = 2400,
            realScreenWidthPx = 1080,
            realScreenHeightPx = 2400,
            minImeHeightPx = 120,
        )
        assertTrue(edgeIme.first)
        assertEquals(2250, edgeIme.second)

        // Fullscreen transparent IME container (imeTop == 0) must still detect visible without pushing bubble offscreen
        val fullscreenIme = InputTargetInspector.evaluateImeWindowBounds(
            imeLeft = 0,
            imeTop = 0,
            imeRight = 1080,
            imeBottom = 2400,
            realScreenWidthPx = 1080,
            realScreenHeightPx = 2400,
            minImeHeightPx = 120,
        )
        assertTrue(fullscreenIme.first)
        assertEquals(0, fullscreenIme.second)

        // Hidden / zero-height IME
        val hiddenIme = InputTargetInspector.evaluateImeWindowBounds(
            imeLeft = 0,
            imeTop = 2400,
            imeRight = 1080,
            imeBottom = 2400,
            realScreenWidthPx = 1080,
            realScreenHeightPx = 2400,
            minImeHeightPx = 120,
        )
        assertFalse(hiddenIme.first)
    }

    @Test
    fun acceptsFocusedCustomEditorsSupportingSetTextWhileRejectingPasswords() {
        assertEquals(
            TargetEligibilityReason.ELIGIBLE,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.instagram.android",
                ownPackageName = "com.svaram.app",
                isEditable = false,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = false,
                inputType = 1,
                boundsWidth = 500,
                boundsHeight = 90,
                supportsSetText = true,
                isFocused = true,
            ),
        )
        assertEquals(
            TargetEligibilityReason.PASSWORD_OR_PIN,
            InputTargetInspector.evaluateEligibility(
                packageName = "com.instagram.android",
                ownPackageName = "com.svaram.app",
                isEditable = false,
                isEnabled = true,
                isVisibleToUser = true,
                isPassword = true,
                inputType = 1,
                boundsWidth = 500,
                boundsHeight = 90,
                supportsSetText = true,
                isFocused = true,
            ),
        )
    }

    @Test
    fun detectsEnabledAccessibilityServiceFromSecureSettingFormats() {
        val flat = "com.svaram.app/com.svaram.app.accessibility.SvaramAccessibilityService"
        val shortName = "com.svaram.app/.accessibility.SvaramAccessibilityService"
        assertTrue(
            PermissionManager.isAccessibilityEnabledInSettings(
                enabledFlag = 1,
                enabledServices = "com.other/.Svc:$shortName",
                expectedFlat = flat,
                expectedShort = shortName,
            ),
        )
        assertTrue(
            PermissionManager.isAccessibilityEnabledInSettings(
                enabledFlag = 1,
                enabledServices = flat,
                expectedFlat = flat,
                expectedShort = shortName,
            ),
        )
        assertFalse(
            PermissionManager.isAccessibilityEnabledInSettings(
                enabledFlag = 0,
                enabledServices = flat,
                expectedFlat = flat,
                expectedShort = shortName,
            ),
        )
    }
}
