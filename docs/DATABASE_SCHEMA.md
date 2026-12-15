# Database Schema (Neon PostgreSQL + Drizzle ORM)

Schema source: `apps/api/src/lib/database/schema.ts`  
Migrations: `apps/api/drizzle/0000_supreme_star_brand.sql`

## Tables

1. `users`: `id`, `google_subject` (unique), `email`, `display_name`, `avatar_url`, `created_at`, `updated_at`.
2. `user_preferences`: `id`, `user_id` (unique FK -> `users.id`), `preferred_language`, `transcription_language_mode`, `auto_punctuation`, `auto_capitalization`.
3. `subscription_products`: `id`, `product_id` (unique), `plan_name`, `monthly_minutes`, `billing_period`, `is_active`.
4. `subscriptions`: `id`, `user_id` (FK), `product_id` (FK), `purchase_token` (unique), `order_id`, `status`, `started_at`, `expires_at`.
5. `usage_periods`: `id`, `user_id` (FK), `period_start`, `period_end`, `allocated_seconds`, `consumed_seconds` (check constraints ensure `0 <= consumed_seconds <= allocated_seconds`).
6. `transcription_jobs`: `id`, `user_id` (FK), `status`, `audio_duration_seconds`, `max_authorized_seconds`, `language`, `deepgram_request_id` (unique), `error_code`, `created_at`, `completed_at`.
7. `transcripts`: `id`, `user_id` (FK), `job_id` (unique FK), `transcript_text`, `detected_language`, `confidence`, `created_at`.
8. `usage_ledger`: `id`, `user_id` (FK), `job_id` (FK), `seconds_charged`, `entry_type`, unique on `(job_id, entry_type)`.

## Neon Setup

1. Create a Neon project at https://console.neon.tech.
2. Copy the **pooled** connection string (`-pooler` hostname) into `DATABASE_URL` in `apps/api/.env`.
3. Run `npm run db:migrate` from `apps/api`.
