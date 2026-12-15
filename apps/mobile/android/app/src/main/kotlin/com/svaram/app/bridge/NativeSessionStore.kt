package com.svaram.app.bridge

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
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
 * Allows SvaramOverlayService and SvaramInputMethodService to perform
 * backend-authorized Deepgram uploads even when Flutter UI is backgrounded.
 * Never stores permanent Deepgram API keys.
 */
object NativeSessionStore {
    private const val PREFS_NAME = "svaram_native_config"
    private const val KEYSTORE_ALIAS = "svaram_session_aes_key"
    private const val KEY_API_BASE_URL = "api_base_url"
    private const val KEY_ENC_SESSION_TOKEN = "enc_session_token"
    private const val KEY_ENC_TOKEN_IV = "enc_session_token_iv"
    private const val KEY_PREFERRED_LANGUAGE = "preferred_language"
    private const val KEY_AUTO_PUNCTUATION = "auto_punctuation"
    private const val KEY_MAX_RECORDING_SEC = "max_recording_sec"
    private const val KEY_SAVE_HISTORY = "save_history"
    private const val KEY_HAPTIC_FEEDBACK = "haptic_feedback"
    private const val KEY_FLOATING_ENABLED = "floating_enabled"
    private const val KEY_PINNED_SNIPPETS = "pinned_snippets"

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
    ) {
        val editor = prefs(context).edit()
        if (!apiBaseUrl.isNullOrBlank()) {
            editor.putString(KEY_API_BASE_URL, apiBaseUrl.trimEnd('/'))
        }
        if (preferredLanguage != null) {
            editor.putString(KEY_PREFERRED_LANGUAGE, preferredLanguage)
        }
        if (autoPunctuation != null) {
            editor.putBoolean(KEY_AUTO_PUNCTUATION, autoPunctuation)
        }
        if (maxRecordingSeconds != null && maxRecordingSeconds > 0) {
            editor.putInt(KEY_MAX_RECORDING_SEC, maxRecordingSeconds.coerceIn(10, 300))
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

    fun clearSessionToken(context: Context) {
        prefs(context).edit()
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

    fun getPreferredLanguage(context: Context): String =
        prefs(context).getString(KEY_PREFERRED_LANGUAGE, "multi") ?: "multi"

    fun isAutoPunctuation(context: Context): Boolean =
        prefs(context).getBoolean(KEY_AUTO_PUNCTUATION, true)

    fun getMaxRecordingSeconds(context: Context): Int =
        prefs(context).getInt(KEY_MAX_RECORDING_SEC, 120).coerceIn(10, 300)

    fun isHapticFeedbackEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_HAPTIC_FEEDBACK, true)

    fun setFloatingBubbleEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_FLOATING_ENABLED, enabled).apply()
    }

    fun isFloatingBubbleEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_FLOATING_ENABLED, false)

    fun savePinnedSnippets(context: Context, snippets: List<NativeSnippet>) {
        val array = JSONArray()
        snippets.take(8).forEach { s ->
            array.put(
                JSONObject().apply {
                    put("title", s.title)
                    put("body", s.body)
                },
            )
        }
        prefs(context).edit().putString(KEY_PINNED_SNIPPETS, array.toString()).apply()
    }

    fun getPinnedSnippets(context: Context): List<NativeSnippet> {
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
