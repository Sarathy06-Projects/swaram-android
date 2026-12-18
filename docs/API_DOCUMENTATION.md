# API Documentation

Base URL: `https://<your-vercel-domain>/api`

All protected endpoints require `Authorization: Bearer <sessionToken>`.

## Endpoints

- `GET /api/health` — Service and Neon database health check.
- `POST /api/auth/google` — Verifies `{ idToken }`, upserts user & preferences, returns `{ sessionToken, expiresAt, user, preferences }`.
- `GET /api/user` — Returns authenticated user profile and preferences.
- `PATCH /api/user` — Updates `preferredLanguage`, `transcriptionLanguageMode`, `autoPunctuation`, `autoCapitalization`.
- `DELETE /api/user` — Permanently deletes the user account and cascades all user data.
- `POST /api/transcription/authorize` — Checks remaining usage, creates a `transcription_jobs` record, and returns `{ jobId, uploadUrl, accessToken, expiresIn, maxDurationSeconds, model, language }`.
- `POST /api/transcription/complete` — Idempotently finalizes a job, stores the transcript, and atomically deducts integer seconds from `usage_periods` + `usage_ledger`. Failed jobs charge `0` seconds.
- `GET /api/transcription/history?page=1&limit=20` — Paginated transcript history for the authenticated user.
- `GET /api/usage` — Returns plan name, allowance, used/remaining minutes & seconds, allowance period bounds, subscriptionExpiresAt and the server-enabled plans catalog.
- `POST /api/subscriptions/verify` — Verifies `{ productId, purchaseToken }` via Google Play Developer API v3 and syncs entitlement. Google supplies the order ID. Responses omit the purchase token.
- `GET /api/subscriptions/status` — Returns current subscription status and usage summary.
