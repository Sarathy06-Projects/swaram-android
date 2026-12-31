package com.svaram.app.bridge

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.svaram.app.language.SpeechConfigSnapshot
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class NativeSnippet(
    val title: String,
    val body: String,
)

/**
 * Private native configuration and KeyStore-encrypted session token store.
 * Single persistent local store on Android so Speech & Language settings survive
 * app restarts, device reboots, logouts/logins, and updates, and are directly
 * read by SvaramOverlayService and SvaramRecordingService.
 * Never stores permanent Deepgram API keys.
 */
object NativeSessionStore {
    private const val PREFS_NAME = "svaram_native_config"
    private const val KEYSTORE_ALIAS = "svaram_session_aes_key"
    private const val KEY_API_BASE_URL = "api_base_url"
    private const val KEY_ENC_SESSION_TOKEN = "enc_session_token"
    private const val KEY_ENC_TOKEN_IV = "enc_session_token_iv"
    private const val KEY_RECOGNITION_MODE = "recognition_mode"
    private const val KEY_PREFERRED_LANGUAGE = "preferred_language"
    private const val KEY_WRITING_STYLE = "writing_style"
    private const val KEY_PER_LANG_WRITING_JSON = "per_lang_writing_json"
    private const val KEY_PREFERRED_HINTS_JSON = "preferred_hints_json"
    private const val KEY_SETTINGS_UPDATED_AT = "settings_updated_at"
    private const val KEY_AUTO_PUNCTUATION = "auto_punctuation"
    private const val KEY_AUTO_CAPITALIZATION = "auto_capitalization"
    private const val KEY_CODE_SWITCH_ENGLISH = "code_switch_english"
    private const val KEY_INDIAN_ENGLISH_ACCENT = "indian_english_accent"
    private const val KEY_CUSTOM_KEYTERMS_JSON = "custom_keyterms_json"
    private const val KEY_MAX_RECORDING_SEC = "max_recording_sec"
    private const val KEY_SAVE_HISTORY = "save_history"
    private const val KEY_HAPTIC_FEEDBACK = "haptic_feedback"
    private const val KEY_FLOATING_ENABLED = "auto_bubble_active_v2"
    private const val KEY_COPY_BUBBLE = "copy_bubble"
    private const val KEY_PINNED_SNIPPETS = "pinned_snippets"
    private const val KEY_ALL_NOTES = "all_notes_json"
    private const val KEY_NOTES_INITIALIZED = "notes_initialized"

    private const val DEFAULT_API_BASE_URL = "https://svaram-api.vercel.app"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveSessionConfig(
        context: Context,
        apiBaseUrl: String?,
        sessionToken: String?,
        preferredLanguage: String?,
        autoPunctuation: Boolean?,
        maxRecordingSeconds: Int?,
        saveHistory: Boolean?,
        hapticFeedback: Boolean?,
        recognitionMode: String? = null,
        writingStyle: String? = null,
        perLanguageWritingPreferences: Map<String, String>? = null,
        preferredLanguageHints: List<String>? = null,
        autoCapitalization: Boolean? = null,
        settingsUpdatedAt: String? = null,
    ) {
        val editor = prefs(context).edit()
        if (!apiBaseUrl.isNullOrBlank()) {
            editor.putString(KEY_API_BASE_URL, apiBaseUrl.trimEnd('/'))
        }
        if (recognitionMode != null) {
            editor.putString(KEY_RECOGNITION_MODE, recognitionMode)
        }
        if (preferredLanguage != null) {
            if (preferredLanguage == "multi" || preferredLanguage.isBlank()) {
                editor.remove(KEY_PREFERRED_LANGUAGE)
            } else {
                editor.putString(KEY_PREFERRED_LANGUAGE, preferredLanguage)
            }
        }
        if (writingStyle != null) {
            editor.putString(KEY_WRITING_STYLE, writingStyle)
        }
        if (perLanguageWritingPreferences != null) {
            editor.putString(
                KEY_PER_LANG_WRITING_JSON,
                JSONObject(perLanguageWritingPreferences).toString(),
            )
        }
        if (preferredLanguageHints != null) {
            editor.putString(
                KEY_PREFERRED_HINTS_JSON,
                JSONArray(preferredLanguageHints).toString(),
            )
        }
        if (settingsUpdatedAt != null) {
            editor.putString(KEY_SETTINGS_UPDATED_AT, settingsUpdatedAt)
        }
        if (autoPunctuation != null) {
            editor.putBoolean(KEY_AUTO_PUNCTUATION, autoPunctuation)
        }
        if (autoCapitalization != null) {
            editor.putBoolean(KEY_AUTO_CAPITALIZATION, autoCapitalization)
        }
        if (maxRecordingSeconds != null && maxRecordingSeconds > 0) {
            editor.putInt(KEY_MAX_RECORDING_SEC, maxRecordingSeconds.coerceIn(1, 10_800))
        }
        if (saveHistory != null) {
            editor.putBoolean(KEY_SAVE_HISTORY, saveHistory)
        }
        if (hapticFeedback != null) {
            editor.putBoolean(KEY_HAPTIC_FEEDBACK, hapticFeedback)
        }

        if (sessionToken != null) {
            if (sessionToken.isBlank()) {
                editor.remove(KEY_ENC_SESSION_TOKEN).remove(KEY_ENC_TOKEN_IV)
            } else {
                val encrypted = encryptToken(sessionToken)
                if (encrypted != null) {
                    editor.putString(KEY_ENC_SESSION_TOKEN, encrypted.first)
                    editor.putString(KEY_ENC_TOKEN_IV, encrypted.second)
                }
            }
        }
        editor.apply()
    }

    fun saveSpeechPreferencesMap(context: Context, payload: Map<String, Any?>) {
        val mode = (payload["recognitionMode"] as? String) ?: "fixed"
        val rawLang = payload["preferredLanguage"] as? String
        val style = (payload["writingStyle"] as? String) ?: "native"

        @Suppress("UNCHECKED_CAST")
        val rawPerLang = payload["perLanguageWritingPreferences"] as? Map<String, Any?>
        val perLang = rawPerLang?.mapValues { it.value?.toString() ?: "native" }

        val rawHints = payload["preferredLanguageHints"] as? List<*>
        val hints = rawHints?.mapNotNull { it?.toString() }

        val editor = prefs(context).edit()
            .putString(KEY_RECOGNITION_MODE, mode)
            .putString(KEY_WRITING_STYLE, style)

        if (mode == "auto") {
            editor.remove(KEY_PREFERRED_LANGUAGE)
        } else {
            val fixedLang = rawLang?.takeIf { it.isNotBlank() && it != "multi" } ?: "en"
            editor.putString(KEY_PREFERRED_LANGUAGE, fixedLang)
        }
        if (perLang != null) {
            editor.putString(KEY_PER_LANG_WRITING_JSON, JSONObject(perLang).toString())
        }
        if (hints != null) {
            editor.putString(KEY_PREFERRED_HINTS_JSON, JSONArray(hints).toString())
        }
        (payload["settingsUpdatedAt"] as? String)?.let {
            editor.putString(KEY_SETTINGS_UPDATED_AT, it)
        }
        (payload["autoPunctuation"] as? Boolean)?.let {
            editor.putBoolean(KEY_AUTO_PUNCTUATION, it)
        }
        (payload["autoCapitalization"] as? Boolean)?.let {
            editor.putBoolean(KEY_AUTO_CAPITALIZATION, it)
        }
        (payload["historyEnabled"] as? Boolean)?.let {
            editor.putBoolean(KEY_SAVE_HISTORY, it)
        }
        (payload["hapticFeedback"] as? Boolean)?.let {
            editor.putBoolean(KEY_HAPTIC_FEEDBACK, it)
        }
        (payload["floatingEnabled"] as? Boolean)?.let {
            editor.putBoolean(KEY_FLOATING_ENABLED, it)
        }
        (payload["hasUsedMultilingual"] as? Boolean)?.let { editor.putBoolean("hasUsedMultilingual", it) }
        (payload["lastFixedLanguage"] as? String)?.let { editor.putString("lastFixedLanguage", it) }
        (payload["hasPendingCloudSync"] as? Boolean)?.let { editor.putBoolean("hasPendingCloudSync", it) }
        (payload["codeSwitchEnglish"] as? Boolean)?.let {
            editor.putBoolean(KEY_CODE_SWITCH_ENGLISH, it)
        }
        (payload["indianEnglishAccent"] as? Boolean)?.let {
            editor.putBoolean(KEY_INDIAN_ENGLISH_ACCENT, it)
        }
        val rawKeyterms = payload["customKeyterms"] as? List<*>
        if (rawKeyterms != null) {
            val cleaned = rawKeyterms.mapNotNull { it?.toString()?.trim()?.takeIf { s -> s.isNotEmpty() } }
            editor.putString(KEY_CUSTOM_KEYTERMS_JSON, JSONArray(cleaned.take(50)).toString())
        }
        editor.apply()
    }

    fun getSpeechPreferencesMap(context: Context): Map<String, Any?> {
        val snap = getSpeechPreferencesSnapshot(context)
        val p = prefs(context)
        return mapOf(
            "hasUsedMultilingual" to p.getBoolean("hasUsedMultilingual", false),
            "lastFixedLanguage" to p.getString("lastFixedLanguage", null),
            "hasPendingCloudSync" to p.getBoolean("hasPendingCloudSync", false),
            "recognitionMode" to snap.recognitionMode,
            "preferredLanguage" to snap.preferredLanguage,
            "writingStyle" to snap.writingStyle,
            "perLanguageWritingPreferences" to snap.perLanguageWritingPreferences,
            "preferredLanguageHints" to snap.preferredLanguageHints,
            "settingsUpdatedAt" to p.getString(KEY_SETTINGS_UPDATED_AT, null),
            "autoPunctuation" to p.getBoolean(KEY_AUTO_PUNCTUATION, true),
            "autoCapitalization" to snap.autoCapitalization,
            "historyEnabled" to p.getBoolean(KEY_SAVE_HISTORY, true),
            "hapticFeedback" to p.getBoolean(KEY_HAPTIC_FEEDBACK, true),
            "floatingEnabled" to p.getBoolean(KEY_FLOATING_ENABLED, true),
            "codeSwitchEnglish" to snap.codeSwitchEnglish,
            "indianEnglishAccent" to snap.indianEnglishAccent,
            "customKeyterms" to snap.customKeyterms,
        )
    }

    fun getSpeechPreferencesSnapshot(context: Context): SpeechConfigSnapshot {
        val p = prefs(context)
        val rawLang = p.getString(KEY_PREFERRED_LANGUAGE, null)
        val storedMode = p.getString(KEY_RECOGNITION_MODE, null)
        val mode = when {
            storedMode == "auto" -> "auto"
            rawLang == "multi" && storedMode == null -> "auto"
            else -> "fixed"
        }
        val preferredLanguage = if (mode == "fixed") {
            rawLang?.takeIf { it.isNotBlank() && it != "multi" } ?: "en"
        } else {
            null
        }
        val writingStyle = p.getString(KEY_WRITING_STYLE, "native") ?: "native"

        val perLang = mutableMapOf(
            "ta" to "native",
            "te" to "native",
            "kn" to "native",
            "ml" to "native",
            "hi" to "native",
        )
        val rawPerLang = p.getString(KEY_PER_LANG_WRITING_JSON, null)
        if (!rawPerLang.isNullOrBlank()) {
            try {
                val obj = JSONObject(rawPerLang)
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    perLang[k] = obj.optString(k, "native")
                }
            } catch (_: Exception) {
                // Keep defaults
            }
        }

        val hints = mutableListOf<String>()
        if (!p.contains(KEY_PREFERRED_HINTS_JSON)) {
            hints.add("en")
        } else {
            val rawHints = p.getString(KEY_PREFERRED_HINTS_JSON, null)
            if (!rawHints.isNullOrBlank()) {
                try {
                    val arr = JSONArray(rawHints)
                    for (i in 0 until arr.length()) {
                        val v = arr.optString(i).trim()
                        if (v.isNotEmpty()) hints.add(v)
                    }
                } catch (_: Exception) {
                    // Keep empty when corrupted
                }
            }
        }

        val keyterms = mutableListOf<String>()
        val rawKeyterms = p.getString(KEY_CUSTOM_KEYTERMS_JSON, null)
        if (!rawKeyterms.isNullOrBlank()) {
            try {
                val arr = JSONArray(rawKeyterms)
                for (i in 0 until arr.length()) {
                    val v = arr.optString(i).trim()
                    if (v.isNotEmpty() && v !in keyterms) keyterms.add(v)
                }
            } catch (_: Exception) {
                // Keep defaults
            }
        }

        return SpeechConfigSnapshot(
            recognitionMode = mode,
            preferredLanguage = preferredLanguage,
            writingStyle = writingStyle,
            perLanguageWritingPreferences = perLang,
            preferredLanguageHints = hints,
            autoCapitalization = p.getBoolean(KEY_AUTO_CAPITALIZATION, true),
            autoPunctuation = isAutoPunctuation(context),
            codeSwitchEnglish = p.getBoolean(KEY_CODE_SWITCH_ENGLISH, true),
            indianEnglishAccent = p.getBoolean(KEY_INDIAN_ENGLISH_ACCENT, false),
            customKeyterms = keyterms,
        )
    }

    fun getCompactOverlayLanguageBadge(context: Context): String {
        val snap = getSpeechPreferencesSnapshot(context)
        if (snap.recognitionMode == "auto" && snap.preferredLanguageHints.size == 1) {
            return compactOverlayBadgeFor("fixed", snap.preferredLanguageHints.first())
        }
        return compactOverlayBadgeFor(snap.recognitionMode, snap.preferredLanguage)
    }

    fun compactOverlayBadgeFor(recognitionMode: String, preferredLanguage: String?): String {
        if (recognitionMode == "auto") return "Auto"
        return when (preferredLanguage?.trim()?.lowercase()) {
            "ta" -> "தமிழ்"
            "te" -> "తెలుగు"
            "kn" -> "ಕನ್ನಡ"
            "ml" -> "മലയാളം"
            "hi" -> "हिन्दी"
            "en" -> "EN"
            "zh" -> "中文"
            "zh-hk" -> "HK"
            "zh-tw" -> "TW"
            "ja" -> "日本語"
            "ko" -> "한국어"
            "nl-be" -> "BE"
            else -> preferredLanguage?.trim()?.takeIf { it.isNotEmpty() }?.uppercase() ?: "Auto"
        }
    }

    fun clearSessionToken(context: Context) {
        prefs(context).edit()
            .remove(KEY_COPY_BUBBLE)
            .remove(KEY_ENC_SESSION_TOKEN)
            .remove(KEY_ENC_TOKEN_IV)
            .apply()
    }

    fun getApiBaseUrl(context: Context): String {
        val stored = prefs(context).getString(KEY_API_BASE_URL, null)
        if (stored.isNullOrBlank() ||
            stored.startsWith("http://127.0.0.1") ||
            stored.startsWith("http://localhost")
        ) {
            return DEFAULT_API_BASE_URL
        }
        return stored
    }

    fun getSessionToken(context: Context): String? {
        val p = prefs(context)
        val cipherText = p.getString(KEY_ENC_SESSION_TOKEN, null) ?: return null
        val iv = p.getString(KEY_ENC_TOKEN_IV, null) ?: return null
        return decryptToken(cipherText, iv)
    }

    fun getPreferredLanguage(context: Context): String {
        val snap = getSpeechPreferencesSnapshot(context)
        return snap.preferredLanguage ?: "multi"
    }

    fun isAutoPunctuation(context: Context): Boolean =
        prefs(context).getBoolean(KEY_AUTO_PUNCTUATION, true)

    fun getMaxRecordingSeconds(context: Context): Int =
        prefs(context).getInt(KEY_MAX_RECORDING_SEC, 120).coerceIn(1, 10_800)

    fun isHapticFeedbackEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_HAPTIC_FEEDBACK, true)

    fun setFloatingBubbleEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_FLOATING_ENABLED, enabled).apply()
    }

    fun wantsCopyBubble(context: Context): Boolean = prefs(context).getBoolean("copy_bubble_preferred", isCopyBubble(context))

    fun preferCopyBubble(context: Context, enabled: Boolean) { prefs(context).edit().putBoolean("copy_bubble_preferred", enabled).apply() }

    fun isCopyBubble(context: Context): Boolean = prefs(context).getBoolean(KEY_COPY_BUBBLE, false)

    fun setCopyBubble(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_COPY_BUBBLE, enabled).apply()
    }

    fun isFloatingBubbleEnabled(context: Context): Boolean =
        isCopyBubble(context) || prefs(context).getBoolean(KEY_FLOATING_ENABLED, true)

    fun ensureDefaultAutoBubbleIfUnset(context: Context) {
        val p = prefs(context)
        if (!p.contains(KEY_FLOATING_ENABLED)) {
            p.edit().putBoolean(KEY_FLOATING_ENABLED, true).apply()
        }
    }

    private fun ensureNotesInitialized(context: Context) {
        val p = prefs(context)
        if (!p.getBoolean(KEY_NOTES_INITIALIZED, false)) {
            p.edit()
                .remove(KEY_PINNED_SNIPPETS)
                .remove(KEY_ALL_NOTES)
                .putBoolean(KEY_NOTES_INITIALIZED, true)
                .apply()
        }
    }

    fun saveAllNotes(context: Context, notes: List<Map<String, Any?>>) {
        ensureNotesInitialized(context)
        val array = JSONArray()
        val pinned = mutableListOf<NativeSnippet>()
        notes.forEach { n ->
            val id = (n["id"] as? String)?.trim().orEmpty()
            val title = (n["title"] as? String)?.trim().orEmpty()
            val body = (n["body"] as? String)?.trim().orEmpty()
            val category = (n["category"] as? String)?.trim().orEmpty().ifEmpty { "Quick replies" }
            val isPinned = n["pinned"] as? Boolean ?: true
            if (title.isNotEmpty() && body.isNotEmpty()) {
                array.put(
                    JSONObject().apply {
                        put("id", id)
                        put("title", title)
                        put("body", body)
                        put("category", category)
                        put("pinned", isPinned)
                    },
                )
                if (isPinned) {
                    pinned.add(NativeSnippet(title, body))
                }
            }
        }
        prefs(context).edit()
            .putString(KEY_ALL_NOTES, array.toString())
            .putBoolean(KEY_NOTES_INITIALIZED, true)
            .apply()
        savePinnedSnippets(context, pinned)
    }

    fun getAllNotes(context: Context): List<Map<String, Any>> {
        ensureNotesInitialized(context)
        val raw = prefs(context).getString(KEY_ALL_NOTES, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    val title = obj.optString("title").trim()
                    val body = obj.optString("body").trim()
                    if (title.isEmpty() || body.isEmpty()) continue
                    add(
                        mapOf(
                            "id" to obj.optString("id").ifBlank { "snip-$i" },
                            "title" to title,
                            "body" to body,
                            "category" to obj.optString("category").ifBlank { "Quick replies" },
                            "pinned" to obj.optBoolean("pinned", true),
                        ),
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun savePinnedSnippets(context: Context, snippets: List<NativeSnippet>) {
        val array = JSONArray()
        snippets.take(20).forEach { s ->
            val title = s.title.trim()
            val body = s.body.trim()
            if (title.isNotEmpty() && body.isNotEmpty()) {
                array.put(
                    JSONObject().apply {
                        put("title", title)
                        put("body", body)
                    },
                )
            }
        }
        prefs(context).edit()
            .putString(KEY_PINNED_SNIPPETS, array.toString())
            .putBoolean(KEY_NOTES_INITIALIZED, true)
            .apply()
    }

    fun getPinnedSnippets(context: Context): List<NativeSnippet> {
        ensureNotesInitialized(context)
        val raw = prefs(context).getString(KEY_PINNED_SNIPPETS, null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    val title = obj.optString("title").trim()
                    val body = obj.optString("body").trim()
                    if (title.isNotEmpty() && body.isNotEmpty()) {
                        add(NativeSnippet(title, body))
                    }
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun getOrCreateKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getKey(KEYSTORE_ALIAS, null) as? SecretKey
        if (existing != null) return existing

        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore",
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEYSTORE_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encryptToken(token: String): Pair<String, String>? {
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
            val encrypted = cipher.doFinal(token.toByteArray(Charsets.UTF_8))
            val encB64 = Base64.encodeToString(encrypted, Base64.NO_WRAP)
            val ivB64 = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
            encB64 to ivB64
        } catch (_: Exception) {
            null
        }
    }

    private fun decryptToken(cipherTextB64: String, ivB64: String): String? {
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val iv = Base64.decode(ivB64, Base64.NO_WRAP)
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
            val plain = cipher.doFinal(Base64.decode(cipherTextB64, Base64.NO_WRAP))
            String(plain, Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }
}
