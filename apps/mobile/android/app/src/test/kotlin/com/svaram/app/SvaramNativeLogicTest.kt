package com.svaram.app

import android.text.InputType
import android.view.inputmethod.EditorInfo
import com.svaram.app.audio.WavAudioRecorder
import com.svaram.app.ime.SvaramInputMethodService
import com.svaram.app.permissions.PermissionManager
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
}
