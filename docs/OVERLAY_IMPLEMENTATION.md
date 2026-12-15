# Floating Overlay Implementation (`WindowManager`)

`SvaramOverlayService` renders a native Android `ImageView` bubble using `WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY` (API 26+).

## Behavior

- **Non-blocking**: Uses `FLAG_NOT_FOCUSABLE | FLAG_LAYOUT_IN_SCREEN` so touches outside the bubble pass through to the underlying app and the focused text field retains focus.
- **Draggable & Persistent**: Tracks `ACTION_DOWN`, `ACTION_MOVE`, and `ACTION_UP`, saving `(x, y)` to `SharedPreferences` (`svaram_overlay_prefs`).
- **Rotation-safe**: `onConfigurationChanged` clamps `(x, y)` to the new `displayMetrics` bounds.
- **Visual state**: `#6558E8` purple when idle; `#E53935` red while recording.
- **Explicit control**: Tap toggles recording (`SvaramRecordingService.startRecording` / `stopRecording`); long-press dismisses the bubble (`hideOverlayBubble`).
