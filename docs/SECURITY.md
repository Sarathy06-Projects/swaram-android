# Security Architecture

- **No client-side secrets**: `DEEPGRAM_API_KEY`, `APP_SESSION_SECRET`, `DATABASE_URL`, and `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` live exclusively in backend environment variables.
- **Zero raw audio retention**: Audio is recorded to app-private cache for the active dictation only, uploaded directly to Deepgram over TLS, and deleted immediately in a `finally` block.
- **Transaction-safe accounting**: `completeTranscriptionJob` uses PostgreSQL transactions, `usage_ledger` unique constraints, and `usage_periods` check constraints (`consumed_seconds <= allocated_seconds`) to prevent duplicate charging and negative balances.
- **Duplicate purchase protection**: `subscriptions.purchase_token` has a `UNIQUE` index; `verifyAndSyncSubscription` rejects tokens already bound to another `user_id`.
- **Input validation & rate limiting**: Every API route validates input with Zod, enforces a 256 KB JSON payload cap in `middleware.ts`, and applies sliding-window rate limiting.
- **Account deletion**: `DELETE /api/user` cascades deletion across all user tables.
