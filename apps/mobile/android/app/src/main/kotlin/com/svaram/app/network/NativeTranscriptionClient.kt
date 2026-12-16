package com.svaram.app.network

import android.content.Context
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.language.MixedSpeech
import com.svaram.app.language.OutputScriptFormatter
import com.svaram.app.language.SpeechConfigSnapshot
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

private class NativeAuthGrant(
    val ok: Boolean,
    val baseUrl: String = "",
    val sessionToken: String = "",
    val jobId: String = "",
    val uploadUrl: String = "",
    val allowedLanguages: List<String> = emptyList(),
    val accessToken: String = "",
    val errorCode: String? = null,
    val errorMessage: String? = null,
)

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
 * Executes Swaram's backend-authorized Deepgram Nova-3 prerecorded pipeline directly
 * from native Android services (floating bubble):
 * - Requests a short-lived grant only when the audio is ready for upload.
 * - Invokes [onTranscriptReady] immediately after Deepgram returns & transliteration formats,
 *   while final billing/history persistence runs right behind it before service exit.
 */
object NativeTranscriptionClient {

    internal fun isDeepgramUploadUrl(url: String): Boolean =
        url.substringBefore('?') == "https://api.deepgram.com/v1/listen" && '#' !in url

    private fun authorize(
        context: Context,
        sessionConfig: SpeechConfigSnapshot,
        estimatedSec: Int = 120,
    ): NativeAuthGrant {
        val baseUrl = NativeSessionStore.getApiBaseUrl(context)
        val sessionToken = NativeSessionStore.getSessionToken(context)
        if (sessionToken.isNullOrBlank()) {
            return NativeAuthGrant(
                ok = false,
                errorCode = "AUTH_REQUIRED",
                errorMessage = "Sign in to Swaram first to enable transcription.",
            )
        }

        val selected = sessionConfig.recognitionLanguages
        val fixed = sessionConfig.requestLanguage
        val authPayload = JSONObject().apply {
            put("recognitionMode", if (fixed == null) "auto" else "fixed")
            if (fixed != null) put("preferredLanguage", fixed)
            put("language", fixed ?: "multi")
            put("preferredLanguageHints", JSONArray(selected))
            put("writingStyle", sessionConfig.writingStyle)
            put("autoPunctuation", sessionConfig.autoPunctuation)
            put("codeSwitchEnglish", sessionConfig.mixEnglish)
            put("indianEnglishAccent", sessionConfig.indianEnglishAccent)
            if (sessionConfig.customKeyterms.isNotEmpty()) {
                put("customKeyterms", JSONArray(sessionConfig.customKeyterms))
            }
            put("estimatedDurationSeconds", estimatedSec.coerceIn(1, 10_800))
        }

        val authRes = postJson(
            url = "$baseUrl/api/transcription/authorize",
            bearerToken = sessionToken,
            body = authPayload,
            timeoutMs = 20_000,
        )
        if (!authRes.ok) {
            return NativeAuthGrant(
                ok = false,
                baseUrl = baseUrl,
                sessionToken = sessionToken,
                errorCode = authRes.errorCode ?: "AUTHORIZE_FAILED",
                errorMessage = authRes.errorMessage ?: "Unable to authorize transcription.",
            )
        }

        val jobId = authRes.json?.optString("jobId").orEmpty()
        val uploadUrl = authRes.json?.optString("uploadUrl").orEmpty()
        val dgAccessToken = authRes.json?.optString("accessToken").orEmpty()
        if (jobId.isEmpty() || uploadUrl.isEmpty() || dgAccessToken.isEmpty()) {
            return NativeAuthGrant(
                ok = false,
                baseUrl = baseUrl,
                sessionToken = sessionToken,
                errorCode = "INVALID_AUTH_RESPONSE",
                errorMessage = "Backend authorization payload was incomplete.",
            )
        }

        return NativeAuthGrant(
            ok = true,
            baseUrl = baseUrl,
            sessionToken = sessionToken,
            jobId = jobId,
            uploadUrl = uploadUrl,
            allowedLanguages = selected,
            accessToken = dgAccessToken,
        )
    }

    fun transcribeWavFile(
        context: Context,
        filePath: String,
        durationMs: Long,
        sessionConfig: SpeechConfigSnapshot = NativeSessionStore.getSpeechPreferencesSnapshot(context),
        onTranscriptReady: ((transcriptText: String, detectedLanguage: String?, detectedLanguages: List<String>) -> Unit)? = null,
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

            val estimatedSec = ((durationMs + 999L) / 1000L).toInt().coerceIn(1, 10_800)

            val grant = authorize(context, sessionConfig, estimatedSec)

            if (!grant.ok) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = grant.errorCode ?: "AUTHORIZE_FAILED",
                    errorMessage = grant.errorMessage ?: "Unable to authorize transcription.",
                )
            }

            // 2. Read & upload WAV directly to Deepgram /v1/listen

            val dgRes = uploadWav(
                url = grant.uploadUrl,
                bearerToken = grant.accessToken,
                contentType = "audio/wav",
                file = file,
                timeoutMs = 120_000,
            )

            if (!dgRes.ok || dgRes.json == null) {
                reportFailure(
                    grant.baseUrl,
                    grant.sessionToken,
                    grant.jobId,
                    dgRes.errorCode ?: "DEEPGRAM_FAILED",
                )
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
            var detectedLanguages = extractLanguages(firstChannel, firstAlt)
            val detectedLang = detectedLanguages.firstOrNull()
                ?: sessionConfig.requestLanguage ?: grant.allowedLanguages.singleOrNull()
            val confidence = if (firstAlt != null && firstAlt.has("confidence")) {
                firstAlt.optDouble("confidence")
            } else {
                null
            }

            if (detectedLanguages.isEmpty() && detectedLang != null) {
                detectedLanguages = listOf(detectedLang)
            }
            val empty = rawTranscript.isBlank()
            if (empty || OutputScriptFormatter.hasDisallowedLanguageOrScript(
                    rawTranscript, detectedLanguages, grant.allowedLanguages,
                )
            ) {
                val code = if (empty) "NO_SPEECH" else "LANGUAGE_MISMATCH"
                reportFailure(grant.baseUrl, grant.sessionToken, grant.jobId, code)
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = code,
                    errorMessage = if (empty) "No speech recognized. Please try again."
                        else "Speech did not match your selected languages. Try a single language.",
                )
            }

            // 3. Apply deterministic Output Script formatting (Native / Romanized)
            val (formattedTranscript, recognized) = MixedSpeech.prepare(
                rawTranscript, sessionConfig, detectedLanguages,
            )
            detectedLanguages = recognized

            // Deliver text to UI/input field immediately before backend ledger round-trip
            onTranscriptReady?.invoke(formattedTranscript, detectedLang, detectedLanguages)

            // 4. Complete job & bill atomically on backend
            val completePayload = JSONObject().apply {
                put("jobId", grant.jobId)
                put("status", "completed")
                put("transcriptText", formattedTranscript)
                if (detectedLang != null) put("detectedLanguage", detectedLang)
                if (confidence != null && !confidence.isNaN()) put("confidence", confidence)
                put("audioDurationSeconds", dgDuration)
                if (requestId != null) put("deepgramRequestId", requestId)
            }

            val completeRes = postJson(
                url = "${grant.baseUrl}/api/transcription/complete",
                bearerToken = grant.sessionToken,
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
                errorMessage = "Unable to complete transcription.",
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
        if (baseUrl.isBlank() || sessionToken.isBlank() || jobId.isBlank()) return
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
        return postBinary(url, bearerToken, "application/json", bytes.size.toLong(), timeoutMs) { it.write(bytes) }
    }

    private fun uploadWav(
        url: String,
        bearerToken: String,
        contentType: String,
        file: File,
        timeoutMs: Int,
    ): HttpJsonResult {
        if (!isDeepgramUploadUrl(url) || bearerToken.isBlank()) {
            return HttpJsonResult(false, errorCode = "INVALID_UPLOAD_GRANT",
                errorMessage = "Invalid transcription authorization.")
        }
        return postBinary(url, bearerToken, contentType, file.length(), timeoutMs) { out ->
            file.inputStream().use { it.copyTo(out, 65536) }
        }
    }

    private fun postBinary(
        url: String,
        bearerToken: String,
        contentType: String,
        length: Long,
        timeoutMs: Int,
        writeBody: (java.io.OutputStream) -> Unit,
    ): HttpJsonResult {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = false
                useCaches = false
                requestMethod = "POST"
                connectTimeout = 15_000
                readTimeout = timeoutMs
                doOutput = true
                setFixedLengthStreamingMode(length)
                setRequestProperty("Authorization", "Bearer $bearerToken")
                setRequestProperty("Content-Type", contentType)
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Connection", "keep-alive")
            }
            conn.outputStream.use(writeBody)

            val status = conn.responseCode
            val stream = if (status in 200..299) conn.inputStream else conn.errorStream
            // Fully reading and closing the stream allows Android's keep-alive pool to reuse TLS sockets.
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
            } else if (contentType == "audio/wav") {
                HttpJsonResult(false, errorCode = "HTTP_$status",
                    errorMessage = "Transcription upload failed. Please try again.")
            } else {
                val apiErr = parsed?.optJSONObject("error")
                val errCode = if (status == 401) "HTTP_401" else apiErr?.optString("code")?.ifEmpty { null }
                    ?: parsed?.optString("err_code")?.ifEmpty { null }
                    ?: "HTTP_$status"
                val errMsg = apiErr?.optString("message")?.ifEmpty { null }
                    ?: parsed?.optString("err_msg")?.ifEmpty { null }
                    ?: "Request failed ($status)"
                HttpJsonResult(ok = false, errorCode = errCode, errorMessage = errMsg)
            }
        } catch (e: Exception) {
            conn?.disconnect()
            HttpJsonResult(
                ok = false,
                errorCode = "NETWORK_ERROR",
                errorMessage = "Unable to reach the server.",
            )
        }
    }
}
