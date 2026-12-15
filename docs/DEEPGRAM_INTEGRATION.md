# Deepgram Integration

## Selected Architecture: Short-Lived Token + Direct Upload

1. Android calls `POST /api/transcription/authorize`.
2. Backend checks the user's remaining `usage_periods` balance, creates a `transcription_jobs` row, and calls Deepgram's official `POST https://api.deepgram.com/v1/auth/grant` (`{ "ttl_seconds": 120 }`) using the backend-only `DEEPGRAM_API_KEY`.
3. Deepgram returns a short-lived `Bearer` JWT (`usage::write` scope only; cannot access Deepgram project/key management APIs).
4. Android uploads the 16kHz 16-bit mono WAV recording directly to `POST https://api.deepgram.com/v1/listen?model=nova-3&language=multi&smart_format=true&punctuate=true` with `Authorization: Bearer <accessToken>`, then immediately deletes the local cache `.wav` file.
5. Android sends the Deepgram `request_id`, `duration`, and transcript to `POST /api/transcription/complete`.
6. If `DEEPGRAM_PROJECT_ID` is configured, the backend queries `GET /v1/projects/{project_id}/requests/{request_id}` to cross-check server-measured duration. Chargeable seconds are always clamped to `max_authorized_seconds`.

## Why Direct Upload?

- Avoids Vercel's 4.5 MB serverless request body limit and keeps Vercel function execution under 1–2 seconds.
- Never embeds the permanent `DEEPGRAM_API_KEY` in the Android APK.
- Avoids storing raw audio in cloud object storage.
