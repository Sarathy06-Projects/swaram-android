# Deepgram Integration

## Short-lived tokens and direct uploads

1. After recording stops and the WAV is ready, Android calls `POST /api/transcription/authorize`. Canceled recordings do not request a grant.
2. The backend checks the remaining allowance and validates language settings. It requests a 30-second token from [Deepgram's grant endpoint](https://developers.deepgram.com/reference/auth/tokens/grant) and creates a transcription job before returning the grant. The response uses `Cache-Control: private, no-store`.
3. Deepgram returns a short-lived `Bearer` JWT (`usage::write` scope only; cannot access Deepgram project/key management APIs).
4. Android streams the recorded PCM16 mono WAV file to the authorized Nova-3 listen URL. Each recording gets one upload attempt. Neither client resends audio for language detection, network failures or a mismatch. Both clients remove the temporary file during cleanup.
5. Android sends the Deepgram `request_id`, `duration`, and transcript to `POST /api/transcription/complete`.
6. If `DEEPGRAM_PROJECT_ID` is configured, the backend queries `GET /v1/projects/{project_id}/requests/{request_id}` to cross-check server-measured duration. Chargeable seconds are always clamped to `max_authorized_seconds`.

## Credential handling

Keep `DEEPGRAM_API_KEY` in the API's server environment. Use separate keys for development and production. The grant API requires Member or higher permissions. Use the minimum permissions needed for enabled features. Keep credentials out of Flutter builds, client environment variables, analytics and logs.

Both Android upload paths accept only `https://api.deepgram.com/v1/listen` and refuse redirects. The short-lived bearer token is usable until expiry. Deepgram does not bind it to a specific Swaram job, so treat it as a credential even though it cannot manage the project.

For routine rotation, create a replacement key in Deepgram, update the production secret, deploy and verify a transcription, then revoke the previous key. Revoke a known compromised key immediately. Never paste keys into chat or commit them.

## Why Direct Upload?

- Avoids Vercel's 4.5 MB serverless request body limit and keeps Vercel function execution under 1–2 seconds.
- Never embeds the permanent `DEEPGRAM_API_KEY` in the Android APK.
- Avoids storing raw audio in cloud object storage.

## Language selection

[Deepgram language hints](https://developers.deepgram.com/docs/nova-3-language-prompting) bias the multilingual decoder. Swaram checks the returned language tags and supported Unicode script ranges before formatting or inserting text. A language can be mislabeled, and scripts shared by several languages are ambiguous.

- An empty selection explicitly requests unrestricted multilingual recognition.
- With English mixing enabled, selecting one non-English language requests that language plus English where supported. Selecting multiple compatible languages adds English once. Turning off mixing removes English from mixed selections.
- A standalone language keeps its dedicated model. It replaces other non-English selections. English words are preserved as returned by the model. There is no second English transcription or automatic translation.
- With mixing disabled, a single selection normally requests a dedicated decoder. In multilingual mode Telugu and Kannada retain the multilingual decoder with a single hint for their short-utterance performance.
- The app checks the response against the effective selection before formatting or insertion. If it detects an unselected language, it asks the speaker to try again. A fallback URL returned for compatibility with older clients is ignored.
- Language labels use Deepgram's detected languages and word tags. The app also checks for Latin words embedded in non-Latin text before romanization. Names and acronyms can make that inference ambiguous. Short mixed results have an editable word preview. Copy, history and text insertion use plain text.

## Synthetic speech check on 17 December 2026

The test used five short, clean Indian neural voices and the prerecorded Nova-3 endpoint. The processed pass decoded to 48 kHz, applied the recorder high-pass filter, ran the compiled Kotlin decimator and level adjustment, and appended 140 ms of silence. Scores count word edits after NFC normalization, lowercasing, punctuation removal and whitespace splitting. Number spellings and scripts are kept distinct.

| Voice | Reference | Five hints, direct 16 kHz | Selected route, processed audio |
| --- | --- | --- | --- |
| Tamil Pallavi | நாளை காலை பத்து மணிக்கு என்னை அழைக்கவும் | 2 / 6 | 0 / 6 |
| Hindi Swara | कल सुबह दस बजे मुझे फोन करना | 1 / 7 | 1 / 7 |
| Telugu Shruti | రేపు ఉదయం పది గంటలకు నాకు ఫోన్ చేయండి | 0 / 7 | 0 / 7 |
| Kannada Sapna | ನಾಳೆ ಬೆಳಿಗ್ಗೆ ಹತ್ತು ಗಂಟೆಗೆ ನನಗೆ ಕರೆ ಮಾಡಿ | 0 / 7 | 0 / 7 |
| Indian English Neerja | Please call me tomorrow morning after the meeting | 0 / 8 | 0 / 8 |

The Hindi response used “phone” for “फोन”. The fixed Telugu decoder returned the first word alone in two trials. Combining each Indian-language sample with the English sample exposed a remaining issue. Telugu and Kannada rendered the English sentence in local script, even with a pause between sentences.

These are routing checks on the same clips used to select the configuration. The two passes change both the decoder and audio preparation. They cannot isolate a DSP improvement or estimate accuracy for a real speaker. Test additional speakers, phone microphones, background noise and naturally mixed sentences before drawing broader conclusions.
