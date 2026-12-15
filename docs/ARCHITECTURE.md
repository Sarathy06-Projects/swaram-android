# System Architecture

Svaram separates UI, Android system integration, API orchestration, and speech inference across four layers:

1. **Flutter UI & State (`apps/mobile/lib/`)**: Manages onboarding, Google Sign-In, permission setup, dashboard, usage display, history, settings, and language preferences via Riverpod and GoRouter.
2. **Kotlin Native Layer (`apps/mobile/android/.../com/svaram/app/`)**:
   - `SvaramOverlayService`: `WindowManager` (`TYPE_APPLICATION_OVERLAY`) draggable bubble.
   - `SvaramRecordingService`: `FOREGROUND_SERVICE_MICROPHONE` service managing `WavAudioRecorder` (`AudioRecord` 16kHz 16-bit mono PCM).
   - `SvaramInputMethodService`: `InputMethodService` committing recognized text via `InputConnection.commitText()`.
   - `MainActivity`: Exposes `MethodChannel("com.svaram.app/native")` and `EventChannel("com.svaram.app/recording_events")`.
3. **Vercel Serverless API (`apps/api/`)**:
   - Verifies Google ID tokens, issues signed HS256 app session JWTs, authorizes transcription jobs, mints short-lived Deepgram `/v1/auth/grant` JWTs, atomically deducts usage in Neon PostgreSQL, and verifies Google Play purchases.
4. **External Services**:
   - **Neon PostgreSQL**: Primary relational store with Drizzle ORM.
   - **Deepgram Nova-3**: Direct Android-to-Deepgram prerecorded audio upload using short-lived `Bearer` JWTs (avoids Vercel 4.5 MB request body limits).
   - **Google Play Developer API v3**: Authoritative subscription state verification.
