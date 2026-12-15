package com.svaram.app.network

import android.content.Context
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.language.OutputScriptFormatter
import com.svaram.app.language.SpeechConfigSnapshot
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

data class NativeTranscriptionOutcome(
    val ok: Boolean,
    val transcriptText: String = "",
    val detectedLanguage: String? = null,
    val detectedLanguages: List<String> = emptyList(),
    val chargedSeconds: Int = 0,
    val errorCode: String? = null,
    val errorMessage: String? = null,
)

/**
 * Executes Svaram's backend-authorized Deepgram Nova-3 prerecorded pipeline directly
 * from native Android services (floating bubble / Svaram Keyboard) using the locked
 * session SpeechConfigSnapshot, formatting output script before insertion.
 */
object NativeTranscriptionClient {

    fun transcribeWavFile(
        context: Context,
        filePath: String,
        durationMs: Long,
        sessionConfig: SpeechConfigSnapshot = NativeSessionStore.getSpeechPreferencesSnapshot(context),
    ): NativeTranscriptionOutcome {
        val file = File(filePath)
        try {
            if (!file.exists() || file.length() <= 44L) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = "RECORDING_TOO_SHORT",
                    errorMessage = "Recording was empty or too short. Hold and speak before stopping.",
                )
            }

            val baseUrl = NativeSessionStore.getApiBaseUrl(context)
            val sessionToken = NativeSessionStore.getSessionToken(context)
            if (sessionToken.isNullOrBlank()) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = "AUTH_REQUIRED",
                    errorMessage = "Sign in to Svaram first to enable transcription.",
                )
            }

            val estimatedSec = ((durationMs + 999L) / 1000L).toInt().coerceIn(1, 300)

            // 1. Authorize job with session Speech & Language settings
            val authPayload = JSONObject().apply {
                put("recognitionMode", sessionConfig.recognitionMode)
                if (sessionConfig.preferredLanguage != null) {
                    put("preferredLanguage", sessionConfig.preferredLanguage)
                    put("language", sessionConfig.preferredLanguage)
                } else {
                    put("language", "multi")
                }
                if (sessionConfig.preferredLanguageHints.isNotEmpty()) {
                    put("preferredLanguageHints", JSONArray(sessionConfig.preferredLanguageHints))
                }
                put("writingStyle", sessionConfig.writingStyle)
                put("estimatedDurationSeconds", estimatedSec)
            }

            val authRes = postJson(
                url = "$baseUrl/api/transcription/authorize",
                bearerToken = sessionToken,
                body = authPayload,
                timeoutMs = 20_000,
            )
            if (!authRes.ok) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = authRes.errorCode ?: "AUTHORIZE_FAILED",
                    errorMessage = authRes.errorMessage ?: "Unable to authorize transcription.",
                )
            }

            val jobId = authRes.json?.optString("jobId").orEmpty()
            val uploadUrl = authRes.json?.optString("uploadUrl").orEmpty()
            val dgAccessToken = authRes.json?.optString("accessToken").orEmpty()
            if (jobId.isEmpty() || uploadUrl.isEmpty() || dgAccessToken.isEmpty()) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = "INVALID_AUTH_RESPONSE",
                    errorMessage = "Backend authorization payload was incomplete.",
                )
            }

            // 2. Upload WAV directly to Deepgram /v1/listen
            val wavBytes = file.readBytes()
            val dgRes = postBinary(
                url = uploadUrl,
                bearerToken = dgAccessToken,
                contentType = "audio/wav",
                bytes = wavBytes,
                timeoutMs = 60_000,
            )

            if (!dgRes.ok || dgRes.json == null) {
                reportFailure(baseUrl, sessionToken, jobId, dgRes.errorCode ?: "DEEPGRAM_FAILED")
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = dgRes.errorCode ?: "DEEPGRAM_FAILED",
                    errorMessage = dgRes.errorMessage ?: "Deepgram transcription failed.",
                )
            }

            val metadata = dgRes.json.optJSONObject("metadata")
            val requestId = metadata?.optString("request_id").orEmpty().ifEmpty { null }
            val dgDuration = metadata?.optDouble("duration", estimatedSec.toDouble()) ?: estimatedSec.toDouble()

            val channels = dgRes.json.optJSONObject("results")?.optJSONArray("channels")
            val firstChannel = if (channels != null && channels.length() > 0) channels.optJSONObject(0) else null
            val alternatives = firstChannel?.optJSONArray("alternatives")
            val firstAlt = if (alternatives != null && alternatives.length() > 0) alternatives.optJSONObject(0) else null

            val rawTranscript = firstAlt?.optString("transcript").orEmpty().trim()
            val detectedLanguages = extractLanguages(firstChannel, firstAlt)
            val detectedLang = detectedLanguages.firstOrNull()
                ?: sessionConfig.preferredLanguage
            val confidence = if (firstAlt != null && firstAlt.has("confidence")) {
                firstAlt.optDouble("confidence")
            } else {
                null
            }

            // 3. Apply Output Script Transformation (Native / Romanized) cleanly before completion & commit
            val formattedTranscript = OutputScriptFormatter.format(rawTranscript, sessionConfig)

            // 4. Complete job & bill atomically on backend
            val completePayload = JSONObject().apply {
                put("jobId", jobId)
                put("status", "completed")
                put("transcriptText", formattedTranscript)
                if (detectedLang != null) put("detectedLanguage", detectedLang)
                if (confidence != null && !confidence.isNaN()) put("confidence", confidence)
                put("audioDurationSeconds", dgDuration)
                if (requestId != null) put("deepgramRequestId", requestId)
            }

            val completeRes = postJson(
                url = "$baseUrl/api/transcription/complete",
                bearerToken = sessionToken,
                body = completePayload,
                timeoutMs = 20_000,
            )

            if (!completeRes.ok) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    transcriptText = formattedTranscript,
                    detectedLanguage = detectedLang,
                    detectedLanguages = detectedLanguages,
                    errorCode = completeRes.errorCode ?: "COMPLETE_FAILED",
                    errorMessage = completeRes.errorMessage ?: "Failed to finalize usage accounting.",
                )
            }

            val chargedSeconds = completeRes.json?.optInt("chargedSeconds", 0) ?: 0
            return NativeTranscriptionOutcome(
                ok = true,
                transcriptText = formattedTranscript,
                detectedLanguage = detectedLang,
                detectedLanguages = detectedLanguages,
                chargedSeconds = chargedSeconds,
            )
        } catch (e: Exception) {
            return NativeTranscriptionOutcome(
                ok = false,
                errorCode = "NATIVE_TRANSCRIBE_ERROR",
                errorMessage = e.message ?: "Unable to complete transcription.",
            )
        } finally {
            if (file.exists()) {
                file.delete()
            }
        }
    }

    private fun extractLanguages(channel: JSONObject?, alt: JSONObject?): List<String> {
        val list = mutableListOf<String>()
        val channelLang = channel?.optString("detected_language").orEmpty().trim()
        if (channelLang.isNotEmpty()) list.add(channelLang)

        val altLangs = alt?.optJSONArray("languages")
        if (altLangs != null) {
            for (i in 0 until altLangs.length()) {
                val code = altLangs.optString(i).trim()
                if (code.isNotEmpty() && code !in list) list.add(code)
            }
        }

        val words = alt?.optJSONArray("words")
        if (words != null) {
            for (i in 0 until words.length()) {
                val wLang = words.optJSONObject(i)?.optString("language").orEmpty().trim()
                if (wLang.isNotEmpty() && wLang !in list) list.add(wLang)
            }
        }
        return list
    }

    private fun reportFailure(
        baseUrl: String,
        sessionToken: String,
        jobId: String,
        errorCode: String,
    ) {
        try {
            postJson(
                url = "$baseUrl/api/transcription/complete",
                bearerToken = sessionToken,
                body = JSONObject().apply {
                    put("jobId", jobId)
                    put("status", "failed")
                    put("errorCode", errorCode)
                },
                timeoutMs = 10_000,
            )
        } catch (_: Exception) {
            // Best-effort cleanup
        }
    }

    private data class HttpJsonResult(
        val ok: Boolean,
        val json: JSONObject? = null,
        val errorCode: String? = null,
        val errorMessage: String? = null,
    )

    private fun postJson(
        url: String,
        bearerToken: String,
        body: JSONObject,
        timeoutMs: Int,
    ): HttpJsonResult {
        val bytes = body.toString().toByteArray(Charsets.UTF_8)
        return postBinary(url, bearerToken, "application/json", bytes, timeoutMs)
    }

    private fun postBinary(
        url: String,
        bearerToken: String,
        contentType: String,
        bytes: ByteArray,
        timeoutMs: Int,
    ): HttpJsonResult {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 15_000
                readTimeout = timeoutMs
                doOutput = true
                setFixedLengthStreamingMode(bytes.size)
                setRequestProperty("Authorization", "Bearer $bearerToken")
                setRequestProperty("Content-Type", contentType)
                setRequestProperty("Accept", "application/json")
            }
            conn.outputStream.use { it.write(bytes) }

            val status = conn.responseCode
            val stream = if (status in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            val parsed = if (text.isNotEmpty()) {
                try {
                    JSONObject(text)
                } catch (_: Exception) {
                    null
                }
            } else {
                null
            }

            if (status in 200..299) {
                HttpJsonResult(ok = true, json = parsed)
            } else {
                val apiErr = parsed?.optJSONObject("error")
                val errCode = apiErr?.optString("code")?.ifEmpty { null }
                    ?: parsed?.optString("err_code")?.ifEmpty { null }
                    ?: "HTTP_$status"
                val errMsg = apiErr?.optString("message")?.ifEmpty { null }
                    ?: parsed?.optString("err_msg")?.ifEmpty { null }
                    ?: "Request failed ($status)"
                HttpJsonResult(ok = false, errorCode = errCode, errorMessage = errMsg)
            }
        } catch (e: Exception) {
            HttpJsonResult(
                ok = false,
                errorCode = "NETWORK_ERROR",
                errorMessage = "Network error reaching server: ${e.message ?: "connection failed"}",
            )
        } finally {
            conn?.disconnect()
        }
    }
}
