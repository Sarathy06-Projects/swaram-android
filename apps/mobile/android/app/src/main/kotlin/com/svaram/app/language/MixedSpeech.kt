package com.svaram.app.language

object MixedSpeech {
    private val word = Regex("""[\p{L}\p{M}\u200C\u200D]+""")
    private val latin = Regex("[a-zA-Z]{2,}")
    private val otherScript = Regex("""[\u0370-\u052F\u0590-\u0FFF\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]""")

    fun prepare(
        raw: String,
        config: SpeechConfigSnapshot,
        detected: List<String>,
    ): Pair<String, List<String>> {
        val codes = detected.map { if (it.substringBefore('-') == "en") "en" else it }
            .filter { it.isNotEmpty() && it != "multi" }.toMutableSet()
        if ((config.mixEnglish || config.recognitionLanguages.isEmpty()) &&
            (codes.size <= 1 || "en" in codes) && otherScript.containsMatchIn(raw)) {
            if (word.findAll(raw).any {
                    latin.matches(it.value) && !it.value.equals("am", true) && !it.value.equals("pm", true)
                }) codes.add("en")
        }
        if (codes.remove("en")) codes.add("en")
        return OutputScriptFormatter.format(raw, config) to codes.toList()
    }
}
