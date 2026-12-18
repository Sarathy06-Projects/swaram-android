package com.svaram.app.language

object MixedSpeech {
    private val word = Regex("""[\p{L}\p{M}\u200C\u200D]+""")
    private val token = Regex("""[\p{L}\p{M}\p{N}_\u200C\u200D]+""")
    private val morningMeeting = Regex(
        """(^|[^\p{L}\p{M}\p{N}_])(மார்னிங்|மோர்னிங்|morning)([ \t]+)மீட்டின்(?=$|[^\p{L}\p{M}\p{N}_])""",
        RegexOption.IGNORE_CASE,
    )
    private val latin = Regex("[a-zA-Z]{2,}")
    private val otherScript = Regex("""[\u0370-\u052F\u0590-\u0FFF\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]""")

    fun prepare(
        raw: String,
        config: SpeechConfigSnapshot,
        detected: List<String>,
    ): Pair<String, List<String>> {
        val codes = detected.map { if (it.substringBefore('-') == "en") "en" else it }
            .filter { it.isNotEmpty() && it != "multi" }.toMutableSet()
        if ((config.mixEnglish || config.recognitionLanguages.isEmpty() || config.requestLanguage != null) &&
            (codes.size <= 1 || "en" in codes) && otherScript.containsMatchIn(raw)) {
            if (word.findAll(raw).any {
                    latin.matches(it.value) && !it.value.equals("am", true) && !it.value.equals("pm", true)
                }) codes.add("en")
        }
        if (codes.remove("en")) codes.add("en")
        // Restore spelling before romanization, without inventing a detection.
        val display = if (config.mixEnglish && "ta" in config.recognitionLanguages) {
            val pair = config.isTamilEnglishPair
            val text = if (pair) morningMeeting.replace(raw) {
                it.groupValues[1] + it.groupValues[2] + it.groupValues[3] + "மீட்டிங்"
            } else raw
            token.replace(text) { match ->
                val value = match.value
                tamilEnglishSpellings[value]?.let { return@replace it }
                if (pair) {
                    for ((ending, suffix) in tamilEndings) {
                        if (!value.endsWith(ending)) continue
                        val stem = value.dropLast(ending.length)
                        val english = tamilEnglishSpellings[stem] ?: tamilEnglishSpellings[stem + "்"] ?: continue
                        return@replace "$english-$suffix"
                    }
                }
                value
            }
        } else raw
        return OutputScriptFormatter.format(display, config) to codes.toList()
    }
}
