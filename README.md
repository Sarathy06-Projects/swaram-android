# Svaram

**Your voice. Everywhere.**

Svaram is a multilingual voice-to-text Android application that lets users dictate naturally into supported Android text fields using a native floating microphone bubble and the Svaram Voice Keyboard (`InputMethodService`), powered by Deepgram Nova-3 Multilingual.

> Svaram is strictly user-initiated. Recording starts only when the user explicitly taps record and never runs as an always-listening background service.

## Architecture Overview

- **Android Mobile App (`apps/mobile/`)**: Flutter (Riverpod, GoRouter, Dio, Secure Storage, Google Sign-In, Google Play Billing) + Native Android Kotlin (`WindowManager` floating overlay, `InputMethodService` keyboard, `AudioRecord` 16kHz PCM WAV recorder, and `FOREGROUND_SERVICE_MICROPHONE` service).
- **Backend API (`apps/api/`)**: Next.js App Router (TypeScript, Node.js runtime, Zod, Drizzle ORM) deployed on Vercel (`apps/api` root directory).
- **Database**: Neon Serverless PostgreSQL (`@neondatabase/serverless` + Drizzle ORM migrations).
- **Speech Recognition**: Deepgram `/v1/listen` (`model=nova-3`, `language=multi` or user-selected language) using short-lived `Bearer` JWTs issued via `POST /v1/auth/grant` so the permanent `DEEPGRAM_API_KEY` never leaves the backend.
- **Billing**: Google Play Billing verified server-side via Google Play Developer API v3 (`purchases.subscriptionsv2.get`).

## Repository Structure

```text
svaram/
├── apps/
│   ├── mobile/          # Flutter + Kotlin Android app
│   └── api/             # Next.js App Router backend + Drizzle/Neon
├── docs/                # Architecture, security, billing, and setup guides
├── .gitignore
└── README.md
```

## Prerequisites

- **Mobile**: Flutter SDK (>= 3.27 / Dart >= 3.6), Android Studio / Android SDK (API 35, `minSdk` 26), JDK 17.
- **Backend**: Node.js >= 20, npm >= 10, Neon PostgreSQL database, Deepgram API key, Google Cloud OAuth Web Client ID, Google Play Console service account.

## Quick Start

### 1. Backend (`apps/api`)

```bash
cd apps/api
cp .env.example .env
# Fill in DATABASE_URL, GOOGLE_CLIENT_ID, APP_SESSION_SECRET, DEEPGRAM_API_KEY, etc.
npm install
npm run db:migrate
npm run dev
```

Run backend verification:

```bash
npm run typecheck
npm test
npm run build
```

### 2. Mobile (`apps/mobile`)

```bash
cd apps/mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --dart-define=SVARAM_API_BASE_URL=https://your-api.vercel.app --dart-define=GOOGLE_SERVER_CLIENT_ID=your-web-client-id.apps.googleusercontent.com
```

## Documentation Index

- [Architecture](docs/ARCHITECTURE.md)
- [Android Permissions](docs/ANDROID_PERMISSIONS.md)
- [Keyboard Implementation](docs/KEYBOARD_IMPLEMENTATION.md)
- [Overlay Implementation](docs/OVERLAY_IMPLEMENTATION.md)
- [API Documentation](docs/API_DOCUMENTATION.md)
- [Database Schema](docs/DATABASE_SCHEMA.md)
- [Deepgram Integration](docs/DEEPGRAM_INTEGRATION.md)
- [Google Auth](docs/GOOGLE_AUTH.md)
- [Google Play Billing](docs/PLAY_BILLING.md)
- [Security](docs/SECURITY.md)
- [Deployment](docs/DEPLOYMENT.md)
