# Google Authentication Setup

1. Create an Android OAuth 2.0 Client ID (with your app's `com.swaram.voiceapp` package name and SHA-1 signing certificate fingerprint) **and** a Web Application OAuth 2.0 Client ID in Google Cloud Console.
2. Pass the **Web Client ID** as:
   - `GOOGLE_CLIENT_ID` in `apps/api/.env` (and Vercel).
   - `--dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>` when building `apps/mobile`.
3. Mobile obtains a Google ID token via `google_sign_in`, sends it to `POST /api/auth/google`, and the backend verifies `iss`, `aud`, `exp`, `sub`, and `email_verified` using `google-auth-library`.
4. Backend issues an HS256 session JWT signed with `APP_SESSION_SECRET`, stored on Android in `EncryptedSharedPreferences` via `flutter_secure_storage`.
