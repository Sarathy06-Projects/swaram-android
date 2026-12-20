package com.svaram.app.network

import android.content.Context
import com.svaram.app.bridge.NativeSessionStore
import com.svaram.app.language.MixedSpeech
import com.svaram.app.audio.RecordingHeader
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

    // Inspect only with a debugger. No words, transcripts, keys or URLs in logcat.
    @Volatile internal var latestDebugResult: Pair<JSONObject, String>? = null
        private set
    private fun trace(stage: String, detail: String) {
        android.util.Log.d("SwaramSpeech", "$stage $detail")
    }

    internal fun isDeepgramUploadUrl(url: String): Boolean =
        url.substringBefore('?') == "https://api.deepgram.com/v1/listen" && '#' !in url

    internal fun matchesGrant(url: String, config: SpeechConfigSnapshot): Boolean {
        if (!isDeepgramUploadUrl(url)) return false
        val params = url.substringAfter('?', "").split('&').groupBy(
            { it.substringBefore('=') }, { it.substringAfter('=', "") })
        val fixed = config.requestLanguage
        val language = if (fixed == "en" && config.indianEnglishAccent) "en-IN" else fixed ?: "multi"
        val hints = if (fixed == null) config.recognitionLanguages else emptyList()
        val sent = params["language_hint"].orEmpty()
        return params["model"] == listOf("nova-3") && params["language"] == listOf(language) &&
            sent.size == hints.size && sent.containsAll(hints) && "version" !in params
    }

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
            if (fixed == null) put("preferredLanguageHints", JSONArray(selected))
            put("autoPunctuation", sessionConfig.autoPunctuation)
            if (fixed != null) put("codeSwitchEnglish", false)
            put("indianEnglishAccent", fixed == "en" && sessionConfig.indianEnglishAccent)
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
            accessToken = dgAccessToken,
        )
    }

    fun transcribeWavFile(
        context: Context,
        filePath: String,
        sessionConfig: SpeechConfigSnapshot = NativeSessionStore.getSpeechPreferencesSnapshot(context),
        onTranscriptReady: ((transcriptText: String, detectedLanguage: String?, detectedLanguages: List<String>) -> Unit)? = null,
    ): NativeTranscriptionOutcome {
        val debug = context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (debug) latestDebugResult = null
        val file = File(filePath)
        try {
            if (!file.exists() || file.length() <= 44L) {
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = "RECORDING_TOO_SHORT",
                    errorMessage = "Recording was empty or too short. Hold and speak before stopping.",
                )
            }

            val header = RecordingHeader.read(file) ?: return NativeTranscriptionOutcome(
                ok = false, errorCode = "INVALID_WAV", errorMessage = "Incomplete or unsupported recording.")
            if (debug) trace("audio", "format=wav/pcm16 rate=${header.rate} channels=1 seconds=${header.seconds} mode=${sessionConfig.recognitionMode} selected=${sessionConfig.recognitionLanguages} scripts=${sessionConfig.perLanguageWritingPreferences}")
            val estimatedSec = kotlin.math.ceil(header.seconds).toInt().coerceIn(1, 10_800)

            val grant = authorize(context, sessionConfig, estimatedSec)

            if (!grant.ok) {
                if (debug) trace("authorization", grant.errorCode ?: "failed")
                return NativeTranscriptionOutcome(
                    ok = false,
                    errorCode = grant.errorCode ?: "AUTHORIZE_FAILED",
                    errorMessage = grant.errorMessage ?: "Unable to authorize transcription.",
                )
            }

            if (!matchesGrant(grant.uploadUrl, sessionConfig)) {
                val code = "INVALID_RECOGNITION_CONFIG"
                if (debug) trace("authorization", code)
                reportFailure(grant.baseUrl, grant.sessionToken, grant.jobId, code)
                return NativeTranscriptionOutcome(ok = false, errorCode = code,
                    errorMessage = "The service returned different language settings. No audio was uploaded.")
            }

            // 2. Read & upload WAV directly to Deepgram /v1/listen

            val start = System.nanoTime()
            val dgRes = uploadWav(
                url = grant.uploadUrl,
                bearerToken = grant.accessToken,
                contentType = "audio/wav",
                file = file,
                timeoutMs = 120_000,
            )

            if (debug) trace("recognition", "job=${grant.jobId} model=nova-3 hints=${if (sessionConfig.requestLanguage == null) sessionConfig.recognitionLanguages else emptyList()} status=${dgRes.status} error=${dgRes.errorCode} latencyMs=${(System.nanoTime()-start)/1000000}")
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
            val dgDuration = metadata?.optDouble("duration", Double.NaN) ?: Double.NaN
            if (requestId == null || !dgDuration.isFinite() || dgDuration <= 0) {
                reportFailure(grant.baseUrl, grant.sessionToken, grant.jobId, "INVALID_DEEPGRAM_RESPONSE")
                return NativeTranscriptionOutcome(ok = false, errorCode = "INVALID_DEEPGRAM_RESPONSE",
                    errorMessage = "Speech recognition returned incomplete recording metadata.")
            }

            val channels = dgRes.json.optJSONObject("results")?.optJSONArray("channels")
            val firstChannel = if (channels != null && channels.length() > 0) channels.optJSONObject(0) else null
            val alternatives = firstChannel?.optJSONArray("alternatives")
            val firstAlt = if (alternatives != null && alternatives.length() > 0) alternatives.optJSONObject(0) else null

            val rawTranscript = firstAlt?.opt("transcript") as? String
            if (rawTranscript.isNullOrBlank() || channels?.length() != 1) {
                val code = if (rawTranscript == null || channels?.length() != 1) "INVALID_DEEPGRAM_RESPONSE" else "NO_SPEECH"
                if (debug) trace("parse", code)
                reportFailure(grant.baseUrl, grant.sessionToken, grant.jobId, code)
                return NativeTranscriptionOutcome(ok = false, errorCode = code,
                    errorMessage = if (code == "NO_SPEECH") "No speech recognized. Please try again."
                        else "Could not read the speech recognition response.")
            }
            val returnedHints = firstAlt?.optJSONArray("languages_hinted")
            if (sessionConfig.requestLanguage == null && returnedHints != null) {
                val expected = sessionConfig.recognitionLanguages.map { it.lowercase() }.toSet()
                val echoed = (0 until returnedHints.length()).map {
                    returnedHints.optString(it).lowercase()
                }.toSet()
                if (echoed != expected) {
                    val code = "DEEPGRAM_HINT_MISMATCH"
                    reportFailure(grant.baseUrl, grant.sessionToken, grant.jobId, code)
                    return NativeTranscriptionOutcome(ok = false, errorCode = code,
                        errorMessage = "Deepgram returned different language hints. Please try again.")
                }
            }
            var detectedLanguages = extractLanguages(firstChannel, firstAlt)
            val detectedLang = detectedLanguages.firstOrNull()
            val confidence = firstAlt?.optDouble("confidence")?.takeIf { it.isFinite() && it in 0.0..1.0 }
            val transformStart = System.nanoTime()
            // 3. Apply deterministic Output Script formatting (Native / Romanized)
            val (formattedTranscript, recognized) = MixedSpeech.prepare(
                rawTranscript, sessionConfig, detectedLanguages,
            )
            if (debug) {
                latestDebugResult = dgRes.json to formattedTranscript
                trace("transform", "id=$requestId detected=$detectedLanguages returnedHints=$returnedHints transformUs=${(System.nanoTime()-transformStart)/1000}")
            }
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
                put("deepgramRequestId", requestId)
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
            if (debug) trace("failure", e.javaClass.simpleName)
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
        val channelLang = (channel?.opt("detected_language") as? String).orEmpty().trim()
        if (channelLang.isNotEmpty()) list.add(channelLang)

        val altLangs = alt?.optJSONArray("languages")
        if (altLangs != null) {
            for (i in 0 until altLangs.length()) {
                val code = (altLangs.opt(i) as? String).orEmpty().trim()
                if (code.isNotEmpty() && code !in list) list.add(code)
            }
        }

        val words = alt?.optJSONArray("words")
        if (words != null) {
            for (i in 0 until words.length()) {
                val wLang = (words.optJSONObject(i)?.opt("language") as? String).orEmpty().trim()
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
        val status: Int? = null,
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
                HttpJsonResult(ok = true, json = parsed, status = status)
            } else if (contentType == "audio/wav") {
                HttpJsonResult(false, status = status, errorCode = "HTTP_$status",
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
