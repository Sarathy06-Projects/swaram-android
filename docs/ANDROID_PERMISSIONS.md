# Android Permissions & Compatibility

## Required Permissions (`AndroidManifest.xml`)

| Permission | Purpose | Android Version Notes |
| --- | --- | --- |
| `INTERNET` | API & Deepgram HTTPS requests | Standard |
| `RECORD_AUDIO` | User-initiated dictation via `AudioRecord` | Runtime permission; overlay permission does **not** grant mic access |
| `SYSTEM_ALERT_WINDOW` | Floating dictation bubble over other apps | User must grant in Android Special App Access (`ACTION_MANAGE_OVERLAY_PERMISSION`) |
| `FOREGROUND_SERVICE` | Foreground service while recording | Required API 28+ |
| `FOREGROUND_SERVICE_MICROPHONE` | Microphone foreground service type | Required API 34+ (Android 14) |
| `POST_NOTIFICATIONS` | Persistent recording notification | Runtime permission on API 33+ (Android 13) |

## Lifecycle & Background Restrictions

- Android 14+ requires `FOREGROUND_SERVICE_MICROPHONE` and an active `RECORD_AUDIO` grant before `startForeground(..., FOREGROUND_SERVICE_TYPE_MICROPHONE)` is called.
- `SvaramRecordingService` runs **only** while the user is actively recording and calls `stopForeground(STOP_FOREGROUND_REMOVE)` + `stopSelf()` immediately on stop.
- OEM battery optimizations (Xiaomi MIUI, Samsung OneUI, Oppo/Vivo) may restrict background overlay services unless the user keeps the bubble visible or disables aggressive battery killing for Svaram.
