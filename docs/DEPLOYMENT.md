# Deployment Guide

## 1. Vercel Backend (`apps/api`)

1. Import the repository in Vercel.
2. Set **Root Directory** to `apps/api`.
3. Configure all environment variables from `apps/api/.env.example`:
   - `DATABASE_URL`
   - `GOOGLE_CLIENT_ID`
   - `APP_SESSION_SECRET`
   - `DEEPGRAM_API_KEY`
   - `DEEPGRAM_PROJECT_ID` (optional)
   - `GOOGLE_PLAY_PACKAGE_NAME`
   - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`
   - `APP_BASE_URL`
4. Run `npm run db:migrate` against your Neon database before or during release.
5. Deploy (`vercel --prod`).

## 2. Android Release (`apps/mobile`)

1. Configure release signing using the local key instructions in [Play release](PLAY_RELEASE.md).
2. Run `flutter build appbundle --release --dart-define=SVARAM_API_BASE_URL=https://your-api.vercel.app --dart-define=GOOGLE_SERVER_CLIENT_ID=your-web-client-id.apps.googleusercontent.com`.
3. Upload the `.aab` to Google Play Console Internal Testing first to verify Google Sign-In and Play Billing.
