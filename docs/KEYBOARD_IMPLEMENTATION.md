# Keyboard Implementation (`InputMethodService`)

Svaram registers `com.svaram.app.ime.SvaramInputMethodService` in `AndroidManifest.xml` with `BIND_INPUT_METHOD` and `res/xml/method.xml` (`supportsSwitchingToNextInputMethod="true"`).

## Text Insertion Mechanism

- Uses `InputConnection.commitText(payload, 1)` directly on the active `currentInputConnection`.
- Inspects `getTextBeforeCursor(1, 0)` to insert a leading space only when needed between existing words.
- **Does not** use Accessibility Services as the primary text-insertion mechanism.
- **Does not** use clipboard copying as the normal insertion mechanism.

## Unsupported & Restricted Fields

`SvaramInputMethodService.isRestrictedInputField()` checks `EditorInfo.inputType` and disables dictation on:
- `TYPE_TEXT_VARIATION_PASSWORD`
- `TYPE_TEXT_VARIATION_VISIBLE_PASSWORD`
- `TYPE_TEXT_VARIATION_WEB_PASSWORD`
- `TYPE_NUMBER_VARIATION_PASSWORD`

If `currentInputConnection` is null (for example, when no text field is focused or an app blocks third-party IMEs), `commitFromHost` returns `NO_INPUT_CONNECTION` and the Transcription Result screen offers a manual Copy fallback.
