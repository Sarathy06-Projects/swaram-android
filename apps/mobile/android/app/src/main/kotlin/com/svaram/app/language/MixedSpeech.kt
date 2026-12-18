package com.svaram.app.language

object MixedSpeech {
    fun prepare(raw: String, config: SpeechConfigSnapshot,
        detected: List<String>): Pair<String, List<String>> =
        OutputScriptFormatter.format(raw, config) to
            detected.filter { it.isNotEmpty() && it != "multi" }.distinct()
}
