package com.svaram.app.language

/**
 * Shared snapshot of user Speech & Language settings captured at recording start
 * so in-flight preference edits never alter an active transcription session.
 */
data class SpeechConfigSnapshot(
    val recognitionMode: String = "fixed", // "auto" | "fixed"
    val preferredLanguage: String? = "en", // "en" | "ta" | "te" | "kn" | "ml" | "hi" | null
    val writingStyle: String = "native", // "native" | "romanized"
    val perLanguageWritingPreferences: Map<String, String> = mapOf(
        "ta" to "native",
        "te" to "native",
        "kn" to "native",
        "ml" to "native",
        "hi" to "native",
    ),
    val preferredLanguageHints: List<String> = listOf("en"),
    val autoCapitalization: Boolean = true,
    val autoPunctuation: Boolean = true,
    val codeSwitchEnglish: Boolean = true,
    val indianEnglishAccent: Boolean = false,
    val customKeyterms: List<String> = emptyList(),
) {
    val recognitionLanguages: List<String>
        get() = if (recognitionMode == "auto") preferredLanguageHints.distinct()
            else listOfNotNull(preferredLanguage)

    val requestLanguage: String?
        get() = if (recognitionMode == "fixed") preferredLanguage else null

    val isTamilEnglishPair: Boolean
        get() = recognitionMode == "auto" && recognitionLanguages.toSet() == setOf("ta", "en")

    val recognitionKeyterms: List<String>
        get() = if (isTamilEnglishPair) (customKeyterms + tamilEnglishPrompts)
            .distinctBy { it.lowercase() }.take(50) else customKeyterms

    val mixEnglish: Boolean
        get() = "en" in recognitionLanguages && recognitionLanguages.any { it != "en" }
}

/**
 * Deterministic Indic script transliteration and transcript normalization pipeline.
 * Runs completely on-device without network latency or LLM API costs:
 * - Preserves ASCII English words, numbers, and punctuation verbatim.
 * - Transliterates Devanagari (hi), Tamil (ta), Telugu (te), Kannada (kn),
 *   and Malayalam (ml) when romanized output is configured.
 * - Never translates spoken meaning.
 */
object OutputScriptFormatter {

    private data class ScriptTable(
        val start: Int,
        val end: Int,
        val code: String,
        val virama: Int,
        val anusvara: Int = -1,
        val visarga: Int = -1,
        val chandrabindu: Int = -1,
        val nukta: Int = -1,
        val independentVowels: Map<Int, String>,
        val matras: Map<Int, String>,
        val consonants: Map<Int, String>,
        val extras: Map<Int, String>,
    )

    private val devanagari = ScriptTable(
        start = 0x0900,
        end = 0x097F,
        code = "hi",
        virama = 0x094D,
        anusvara = 0x0902,
        visarga = 0x0903,
        chandrabindu = 0x0901,
        nukta = 0x093C,
        independentVowels = mapOf(
            0x0904 to "a", 0x0905 to "a", 0x0906 to "aa", 0x0907 to "i", 0x0908 to "ee",
            0x0909 to "u", 0x090A to "oo", 0x090B to "ri", 0x090D to "e", 0x090E to "e",
            0x090F to "e", 0x0910 to "ai", 0x0911 to "o", 0x0912 to "o", 0x0913 to "o",
            0x0914 to "au", 0x0972 to "a",
        ),
        matras = mapOf(
            0x093E to "aa", 0x093F to "i", 0x0940 to "ee", 0x0941 to "u", 0x0942 to "oo",
            0x0943 to "ri", 0x0945 to "e", 0x0946 to "e", 0x0947 to "e", 0x0948 to "ai",
            0x0949 to "o", 0x094A to "o", 0x094B to "o", 0x094C to "au", 0x094E to "e",
        ),
        consonants = mapOf(
            0x0915 to "k", 0x0916 to "kh", 0x0917 to "g", 0x0918 to "gh", 0x0919 to "ng",
            0x091A to "ch", 0x091B to "chh", 0x091C to "j", 0x091D to "jh", 0x091E to "ny",
            0x091F to "t", 0x0920 to "th", 0x0921 to "d", 0x0922 to "dh", 0x0923 to "n",
            0x0924 to "t", 0x0925 to "th", 0x0926 to "d", 0x0927 to "dh", 0x0928 to "n",
            0x0929 to "n", 0x092A to "p", 0x092B to "ph", 0x092C to "b", 0x092D to "bh",
            0x092E to "m", 0x092F to "y", 0x0930 to "r", 0x0931 to "r", 0x0932 to "l",
            0x0933 to "l", 0x0934 to "l", 0x0935 to "v", 0x0936 to "sh", 0x0937 to "sh",
            0x0938 to "s", 0x0939 to "h",
            0x0958 to "q", 0x0959 to "kh", 0x095A to "gh", 0x095B to "z", 0x095C to "r",
            0x095D to "rh", 0x095E to "f", 0x095F to "y",
        ),
        extras = mapOf(
            0x0964 to ".", 0x0965 to ".", 0x0966 to "0", 0x0967 to "1", 0x0968 to "2",
            0x0969 to "3", 0x096A to "4", 0x096B to "5", 0x096C to "6", 0x096D to "7",
            0x096E to "8", 0x096F to "9",
        ),
    )

    private val tamil = ScriptTable(
        start = 0x0B80,
        end = 0x0BFF,
        code = "ta",
        virama = 0x0BCD,
        anusvara = 0x0B82,
        visarga = 0x0B83,
        independentVowels = mapOf(
            0x0B85 to "a", 0x0B86 to "aa", 0x0B87 to "i", 0x0B88 to "ee", 0x0B89 to "u",
            0x0B8A to "oo", 0x0B8E to "e", 0x0B8F to "ae", 0x0B90 to "ai", 0x0B92 to "o",
            0x0B93 to "oo", 0x0B94 to "au",
        ),
        matras = mapOf(
            0x0BBE to "aa", 0x0BBF to "i", 0x0BC0 to "ee", 0x0BC1 to "u", 0x0BC2 to "oo",
            0x0BC6 to "e", 0x0BC7 to "ae", 0x0BC8 to "ai", 0x0BCA to "o", 0x0BCB to "o",
            0x0BCC to "au", 0x0BD7 to "au",
        ),
        consonants = mapOf(
            0x0B95 to "k", 0x0B99 to "ng", 0x0B9A to "s", 0x0B9C to "j", 0x0B9E to "nj",
            0x0B9F to "t", 0x0BA3 to "n", 0x0BA4 to "th", 0x0BA8 to "n", 0x0BA9 to "n",
            0x0BAA to "p", 0x0BAE to "m", 0x0BAF to "y", 0x0BB0 to "r", 0x0BB1 to "r",
            0x0BB2 to "l", 0x0BB3 to "l", 0x0BB4 to "zh", 0x0BB5 to "v", 0x0BB6 to "sh",
            0x0BB7 to "sh", 0x0BB8 to "s", 0x0BB9 to "h",
        ),
        extras = mapOf(
            0x0BE6 to "0", 0x0BE7 to "1", 0x0BE8 to "2", 0x0BE9 to "3", 0x0BEA to "4",
            0x0BEB to "5", 0x0BEC to "6", 0x0BED to "7", 0x0BEE to "8", 0x0BEF to "9",
        ),
    )

    private val telugu = ScriptTable(
        start = 0x0C00,
        end = 0x0C7F,
        code = "te",
        virama = 0x0C4D,
        anusvara = 0x0C02,
        visarga = 0x0C03,
        chandrabindu = 0x0C01,
        independentVowels = mapOf(
            0x0C05 to "a", 0x0C06 to "aa", 0x0C07 to "i", 0x0C08 to "ee", 0x0C09 to "u",
            0x0C0A to "oo", 0x0C0B to "ru", 0x0C0E to "e", 0x0C0F to "ee", 0x0C10 to "ai",
            0x0C12 to "o", 0x0C13 to "oo", 0x0C14 to "au",
        ),
        matras = mapOf(
            0x0C3E to "aa", 0x0C3F to "i", 0x0C40 to "ee", 0x0C41 to "u", 0x0C42 to "oo",
            0x0C43 to "ru", 0x0C46 to "e", 0x0C47 to "ee", 0x0C48 to "ai", 0x0C4A to "o",
            0x0C4B to "oo", 0x0C4C to "au",
        ),
        consonants = mapOf(
            0x0C15 to "k", 0x0C16 to "kh", 0x0C17 to "g", 0x0C18 to "gh", 0x0C19 to "ng",
            0x0C1A to "ch", 0x0C1B to "chh", 0x0C1C to "j", 0x0C1D to "jh", 0x0C1E to "ny",
            0x0C1F to "t", 0x0C20 to "th", 0x0C21 to "d", 0x0C22 to "dh", 0x0C23 to "n",
            0x0C24 to "t", 0x0C25 to "th", 0x0C26 to "d", 0x0C27 to "dh", 0x0C28 to "n",
            0x0C2A to "p", 0x0C2B to "ph", 0x0C2C to "b", 0x0C2D to "bh", 0x0C2E to "m",
            0x0C2F to "y", 0x0C30 to "r", 0x0C31 to "r", 0x0C32 to "l", 0x0C33 to "l",
            0x0C34 to "zh", 0x0C35 to "v", 0x0C36 to "sh", 0x0C37 to "sh", 0x0C38 to "s",
            0x0C39 to "h",
        ),
        extras = mapOf(
            0x0C66 to "0", 0x0C67 to "1", 0x0C68 to "2", 0x0C69 to "3", 0x0C6A to "4",
            0x0C6B to "5", 0x0C6C to "6", 0x0C6D to "7", 0x0C6E to "8", 0x0C6F to "9",
        ),
    )

    private val kannada = ScriptTable(
        start = 0x0C80,
        end = 0x0CFF,
        code = "kn",
        virama = 0x0CCD,
        anusvara = 0x0C82,
        visarga = 0x0C83,
        independentVowels = mapOf(
            0x0C85 to "a", 0x0C86 to "aa", 0x0C87 to "i", 0x0C88 to "ee", 0x0C89 to "u",
            0x0C8A to "oo", 0x0C8B to "ru", 0x0C8E to "e", 0x0C8F to "ee", 0x0C90 to "ai",
            0x0C92 to "o", 0x0C93 to "oo", 0x0C94 to "au",
        ),
        matras = mapOf(
            0x0CBE to "aa", 0x0CBF to "i", 0x0CC0 to "ee", 0x0CC1 to "u", 0x0CC2 to "oo",
            0x0CC3 to "ru", 0x0CC6 to "e", 0x0CC7 to "ee", 0x0CC8 to "ai", 0x0CCA to "o",
            0x0CCB to "oo", 0x0CCC to "au",
        ),
        consonants = mapOf(
            0x0C95 to "k", 0x0C96 to "kh", 0x0C97 to "g", 0x0C98 to "gh", 0x0C99 to "ng",
            0x0C9A to "ch", 0x0C9B to "chh", 0x0C9C to "j", 0x0C9D to "jh", 0x0C9E to "ny",
            0x0C9F to "t", 0x0CA0 to "th", 0x0CA1 to "d", 0x0CA2 to "dh", 0x0CA3 to "n",
            0x0CA4 to "t", 0x0CA5 to "th", 0x0CA6 to "d", 0x0CA7 to "dh", 0x0CA8 to "n",
            0x0CAA to "p", 0x0CAB to "ph", 0x0CAC to "b", 0x0CAD to "bh", 0x0CAE to "m",
            0x0CAF to "y", 0x0CB0 to "r", 0x0CB1 to "r", 0x0CB2 to "l", 0x0CB3 to "l",
            0x0CB4 to "zh", 0x0CB5 to "v", 0x0CB6 to "sh", 0x0CB7 to "sh", 0x0CB8 to "s",
            0x0CB9 to "h",
        ),
        extras = mapOf(
            0x0CE6 to "0", 0x0CE7 to "1", 0x0CE8 to "2", 0x0CE9 to "3", 0x0CEA to "4",
            0x0CEB to "5", 0x0CEC to "6", 0x0CED to "7", 0x0CEE to "8", 0x0CEF to "9",
        ),
    )

    private val malayalam = ScriptTable(
        start = 0x0D00,
        end = 0x0D7F,
        code = "ml",
        virama = 0x0D4D,
        anusvara = 0x0D02,
        visarga = 0x0D03,
        independentVowels = mapOf(
            0x0D05 to "a", 0x0D06 to "aa", 0x0D07 to "i", 0x0D08 to "ee", 0x0D09 to "u",
            0x0D0A to "oo", 0x0D0B to "ru", 0x0D0E to "e", 0x0D0F to "ee", 0x0D10 to "ai",
            0x0D12 to "o", 0x0D13 to "oo", 0x0D14 to "au",
        ),
        matras = mapOf(
            0x0D3E to "aa", 0x0D3F to "i", 0x0D40 to "ee", 0x0D41 to "u", 0x0D42 to "oo",
            0x0D43 to "ru", 0x0D46 to "e", 0x0D47 to "ee", 0x0D48 to "ai", 0x0D4A to "o",
            0x0D4B to "oo", 0x0D4C to "au", 0x0D57 to "au",
        ),
        consonants = mapOf(
            0x0D15 to "k", 0x0D16 to "kh", 0x0D17 to "g", 0x0D18 to "gh", 0x0D19 to "ng",
            0x0D1A to "ch", 0x0D1B to "chh", 0x0D1C to "j", 0x0D1D to "jh", 0x0D1E to "nj",
            0x0D1F to "t", 0x0D20 to "th", 0x0D21 to "d", 0x0D22 to "dh", 0x0D23 to "n",
            0x0D24 to "th", 0x0D25 to "th", 0x0D26 to "d", 0x0D27 to "dh", 0x0D28 to "n",
            0x0D29 to "n", 0x0D2A to "p", 0x0D2B to "ph", 0x0D2C to "b", 0x0D2D to "bh",
            0x0D2E to "m", 0x0D2F to "y", 0x0D30 to "r", 0x0D31 to "r", 0x0D32 to "l",
            0x0D33 to "l", 0x0D34 to "zh", 0x0D35 to "v", 0x0D36 to "sh", 0x0D37 to "sh",
            0x0D38 to "s", 0x0D39 to "h",
            0x0D7A to "n", 0x0D7B to "n", 0x0D7C to "r", 0x0D7D to "l", 0x0D7E to "l", 0x0D7F to "k",
        ),
        extras = mapOf(
            0x0D66 to "0", 0x0D67 to "1", 0x0D68 to "2", 0x0D69 to "3", 0x0D6A to "4",
            0x0D6B to "5", 0x0D6C to "6", 0x0D6D to "7", 0x0D6E to "8", 0x0D6F to "9",
        ),
    )

    private val tables = listOf(devanagari, tamil, telugu, kannada, malayalam)

    private val nuktaOverrides = mapOf(
        0x0915 to "q",
        0x0916 to "kh",
        0x0917 to "gh",
        0x091C to "z",
        0x0921 to "r",
        0x0922 to "rh",
        0x092B to "f",
        0x092F to "y",
    )

    private val chilluConsonants = setOf(0x0D7A, 0x0D7B, 0x0D7C, 0x0D7D, 0x0D7E, 0x0D7F)

    private fun findScriptTable(cp: Int): ScriptTable? =
        tables.firstOrNull { cp in it.start..it.end }

    private fun shouldTransliterate(table: ScriptTable, config: SpeechConfigSnapshot): Boolean {
        if (table.code == "hi" && config.recognitionMode == "auto" && "mr" in config.preferredLanguageHints) return false
        if (table.code == "hi" && config.requestLanguage?.let { it != "hi" && it != "en" } == true) {
            return false
        }
        val perLang = config.perLanguageWritingPreferences[table.code]
        if (perLang != null) {
            return perLang == "romanized"
        }
        return config.writingStyle == "romanized"
    }

    private val devanagariBilabials = setOf(0x092A, 0x092B, 0x092C, 0x092D, 0x092E)

    fun format(text: String, config: SpeechConfigSnapshot): String {
        val normalized = text
            .replace(Regex("[ \\t]+"), " ")
            .replace(Regex(" +([.,!?;:])"), "$1")
            .trim()
        if (normalized.isEmpty()) return ""
        val hasAnyRomanizedPref = config.perLanguageWritingPreferences.values.any { it == "romanized" }
        if (config.recognitionMode == "auto" && config.writingStyle == "native" && !hasAnyRomanizedPref) {
            return if (config.autoCapitalization) capitalizeSentenceStarts(normalized) else normalized
        }
        if (config.recognitionMode == "fixed" && config.preferredLanguage in setOf("en", "zh", "ja", "es", "de") && !hasAnyRomanizedPref) {
            return if (config.autoCapitalization) capitalizeSentenceStarts(normalized) else normalized
        }

        val sb = StringBuilder()
        var idx = 0
        while (idx < normalized.length) {
            val cp = normalized.codePointAt(idx)
            val charLen = Character.charCount(cp)
            val table = findScriptTable(cp)
            if (table != null && shouldTransliterate(table, config)) {
                val span = mutableListOf<Int>()
                while (idx < normalized.length) {
                    val cur = normalized.codePointAt(idx)
                    val curTable = findScriptTable(cur)
                    if (curTable?.code == table.code || cur == 0x200C || cur == 0x200D) {
                        span.add(cur)
                        idx += Character.charCount(cur)
                    } else {
                        break
                    }
                }
                sb.append(transliterateSpan(span, table))
            } else {
                sb.appendCodePoint(cp)
                idx += charLen
            }
        }

        val cleaned = sb.toString().replace(Regex(" +([.,!?;:])"), "$1")
        return if (config.autoCapitalization) capitalizeSentenceStarts(cleaned) else cleaned
    }

    private fun tamilContextConsonant(
        cp: Int,
        defaultCons: String,
        prevViramaBaseCp: Int,
        nextAfterViramaCp: Int,
    ): String {
        // Virama consonant before another consonant
        if (nextAfterViramaCp != -1) {
            return when {
                cp == 0x0B9A && nextAfterViramaCp == 0x0B9A -> "ch"
                cp == 0x0B99 && nextAfterViramaCp == 0x0B95 -> "n"
                cp == 0x0BB1 && nextAfterViramaCp == 0x0BB1 -> "t"
                else -> defaultCons
            }
        }
        // Post-nasal / geminate voicing rules in Tamil
        return when {
            prevViramaBaseCp == 0x0B9A && cp == 0x0B9A -> "ch"
            prevViramaBaseCp == 0x0B9E && cp == 0x0B9A -> "j"
            prevViramaBaseCp == 0x0B99 && cp == 0x0B95 -> "g"
            prevViramaBaseCp == 0x0BB1 && cp == 0x0BB1 -> "r"
            prevViramaBaseCp == 0x0BA9 && cp == 0x0BB1 -> "dr"
            (prevViramaBaseCp == 0x0BA3 || prevViramaBaseCp == 0x0BA9) && cp == 0x0B9F -> "d"
            prevViramaBaseCp == 0x0BAE && cp == 0x0BAA -> "b"
            prevViramaBaseCp == 0x0BA8 && cp == 0x0BA4 -> "dh"
            else -> defaultCons
        }
    }

    private fun transliterateSpan(cps: List<Int>, table: ScriptTable): String {
        val out = StringBuilder()
        var i = 0
        var prevViramaBaseCp = -1
        while (i < cps.size) {
            val cp = cps[i]
            val extra = table.extras[cp]
            if (extra != null) {
                out.appendCodePoint(cp)
                prevViramaBaseCp = -1
                i++
                continue
            }

            val vowel = table.independentVowels[cp]
            if (vowel != null) {
                out.append(vowel)
                prevViramaBaseCp = -1
                i++
                continue
            }

            if (cp == table.anusvara) {
                val nextCp = if (i + 1 < cps.size) cps[i + 1] else -1
                if (table.code == "hi") {
                    out.append(if (nextCp in devanagariBilabials) "m" else "n")
                } else {
                    out.append("m")
                }
                prevViramaBaseCp = -1
                i++
                continue
            }
            if (cp == table.chandrabindu) {
                out.append("n")
                prevViramaBaseCp = -1
                i++
                continue
            }
            if (cp == table.visarga) {
                val nextCp = if (i + 1 < cps.size) cps[i + 1] else -1
                if (table.code == "ta" && cp == 0x0B83 && nextCp == 0x0BAA) {
                    // Aytham + ப (ஃப) approximates loanword 'f'
                    out.append("f")
                    val afterCons = if (i + 2 < cps.size) cps[i + 2] else -1
                    val matra = table.matras[afterCons]
                    if (afterCons == table.virama) {
                        i += 3
                    } else if (matra != null) {
                        out.append(matra)
                        i += 3
                    } else {
                        out.append('a')
                        i += 2
                    }
                    prevViramaBaseCp = -1
                    continue
                }
                out.append("h")
                prevViramaBaseCp = -1
                i++
                continue
            }

            var cons = table.consonants[cp]
            if (cons != null) {
                if (cp in chilluConsonants) {
                    out.append(cons)
                    prevViramaBaseCp = -1
                    i++
                    continue
                }

                if (table.nukta != -1 && i + 1 < cps.size && cps[i + 1] == table.nukta) {
                    cons = nuktaOverrides[cp] ?: cons
                    i++
                }

                val nextCp = if (i + 1 < cps.size) cps[i + 1] else -1
                if (nextCp == table.virama) {
                    val afterCons = if (i + 2 < cps.size) cps[i + 2] else -1
                    val effective = if (table.code == "ta") {
                        tamilContextConsonant(cp, cons, prevViramaBaseCp, afterCons)
                    } else {
                        cons
                    }
                    out.append(effective)
                    prevViramaBaseCp = cp
                    i += 2
                    continue
                }

                val voiced = cp == 0x0B95 && i > 0 && prevViramaBaseCp == -1 &&
                    (cps[i-1] in table.matras || cps[i-1] in table.independentVowels || cps[i-1] in table.consonants)
                val effective = if (voiced) "g" else if (table.code == "ta") {
                    tamilContextConsonant(cp, cons, prevViramaBaseCp, -1)
                } else {
                    cons
                }
                prevViramaBaseCp = -1

                val matra = table.matras[nextCp]
                if (matra != null) {
                    out.append(effective).append(matra)
                    i += 2
                    continue
                }

                val atEnd = i + 1 >= cps.size
                if (table.code == "hi" && atEnd && out.isNotEmpty()) {
                    out.append(effective)
                } else {
                    out.append(effective).append('a')
                }
                i++
                continue
            }

            if (cp == table.virama || cp == table.nukta || cp == 0x200C || cp == 0x200D) {
                i++
                continue
            }

            prevViramaBaseCp = -1
            val matraOnly = table.matras[cp]
            if (matraOnly != null) {
                out.append(matraOnly)
                i++
                continue
            }

            out.appendCodePoint(cp)
            i++
        }
        return out.toString()
    }

    private fun capitalizeSentenceStarts(text: String): String {
        val regex = Regex("(^\\s*|[.!?]\\s+)([a-z])")
        return regex.replace(text) { match ->
            match.groupValues[1] + match.groupValues[2].uppercase()
        }
    }

}
