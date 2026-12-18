# Swaram multilingual audit, 18 December 2026

## Release decision

Hold the multilingual accuracy claim. Request routing and text preservation have regression coverage. Real human recordings still show missing or locally spelled English in raw recognition. No deployment, subscription change, authentication change or new cloud storage is required for the benchmark. Shipping the changes requires deploying the updated API and updating the app.

## A. Root causes

- Dart and Kotlin independently reinterpreted some multilingual combinations as fixed. They also added English even when it was absent from the stored selection. The API special-cased one hint and could substitute a mono decoder. Both upload paths previously treated other language tags and script ranges as grounds to discard the whole response.
- No legacy version pin was present. The [October update](https://developers.deepgram.com/changelog/2026/10/23) describes 55 languages on hosted Nova-3. [Prompting](https://developers.deepgram.com/docs/nova-3-language-prompting) documents soft hints. [Models and languages](https://developers.deepgram.com/docs/models-languages-overview) lists Malayalam as monolingual. Neither native Malayalam nor its Romanized output implies Malayalam-English model support.
- The app uses HTTP POST with a completed WAV. No live speech WebSocket, interim event or reconnect implementation exists. Streaming file bytes to an HTTP request is still pre-recorded recognition. No new WebSocket pathway was added.
- Stored writing preferences could appear to affect recognition because the snapshot combined settings, language metadata was incomplete, and conversion removed evidence of the original script. Hints, detections and literal text must be examined separately.
- Several public mixed clips had very different speaker levels. Matching levels alone did not recover English spelling. No microphone, HAL, or DSP cause can be inferred from these prerecorded inputs.

## B–C. Registry and requests

The API registry and resolveRecognition in apps/api/src/lib/language/capabilities.ts own request decisions. The Flutter catalog in lib/core/constants/languages.dart and test/nova3.json share a versioned contract with the backend. The registry code doubles as the canonical provider identifier. Each supported hint can coexist with other hints. Fixed-only languages cannot. Xhosa is available as a hint but absent from the referenced mono list. The app defaults to fixed English.

The API builds a single [pre-recorded request](https://developers.deepgram.com/reference/speech-to-text/listen-pre-recorded) in src/lib/deepgram/service.ts. src/lib/services/transcription.service.ts authorizes it. Examples omit formatting and vocabulary parameters.

```text
POST https://api.deepgram.com/v1/listen
Content-Type: audio/wav

model=nova-3&language=multi
model=nova-3&language=multi&language_hint=ta&language_hint=en
model=nova-3&language=multi&language_hint=hi&language_hint=en
model=nova-3&language=multi&language_hint=te&language_hint=en
model=nova-3&language=multi&language_hint=kn&language_hint=en
model=nova-3&language=multi&language_hint=ta&language_hint=te&language_hint=en
model=nova-3&language=ta
model=nova-3&language=ml
```

Before uploading, Android and Flutter compare model, language, and repeated hints with the snapshot. A stale or pinned grant fails explicitly before sending speech. One long-lived key stays on the server. The [grant endpoint](https://developers.deepgram.com/reference/auth/tokens/grant) produces temporary voice API credentials. The app accepts the exact HTTPS listen destination, disables redirects, streams audio once, and cleans up the file on the normal success and failure paths. The 30-second token is reusable until expiry and is not cryptographically tied to one job. Abrupt process death may leave cache files. A dropped completion event can still affect accounting. No second recognition request or LLM is used.

## D–H. Android and Flutter paths

Android paths below start at apps/mobile/android/app/src/main/kotlin/com/svaram/app. Dart paths start at apps/mobile/lib.

- audio/WavAudioRecorder.kt uses AudioRecord, mono VOICE_RECOGNITION or MIC with optional suppression, roughly 40 ms reads, and a blocking writer thread. Preferred 48 kHz float or PCM16 is filtered and decimated to 16 kHz. Direct 16 kHz and 44.1 kHz are fallbacks. WAV is uncompressed PCM16. Recording pauses discard samples. No silence endpoint trims words. The existing 90 ms drain, 150 ms minimum and 140 ms silence tail remain. AudioDspProcessor applies noise-limited gain and peak control for payloads up to 24 MB. Larger recordings skip the in-memory enhancement. Metering is independent of output. Device format and writer completion are checked. audio/RecordingHeader.kt and core/services/speech_diagnostics.dart validate rate, sizes, channels and format without another transcode.
- features/recording/dictation_controller.dart and network/NativeTranscriptionClient.kt capture preferences per recording and use server-issued URLs. core/services/deepgram_upload_service.dart parses the top mono hypothesis, original transcript, duration, confidence, request ID, hinted and detected lists and optional word objects. Android retains the original JSON through formatting. A missing hypothesis is an error. Empty speech is distinct. Missing tags never block words.
- core/services/output_script_formatter.dart and language/OutputScriptFormatter.kt use Indic script spans, consonants, vowel marks, virama and contextual rules. The Tamil example is covered on both runtimes. Digits, punctuation and Latin tokens survive transformation. Automatic capitalization and whitespace formatting can affect case and spacing. core/services/mixed_speech.dart and language/MixedSpeech.kt may infer English for UI highlighting from Latin text. Inferred labels are not used for benchmark detection. Romanization is approximate, especially loanwords, Hindi schwa deletion and shared Devanagari. Hindi conversion is conservatively disabled when Marathi is selected alongside it.
- features/languages/languages_controller.dart, features/languages/languages_screen.dart, features/home/home_screen.dart and bridge/NativeSessionStore.kt preserve selections, local sync flags and independent writing preferences. A stale unsupported hint can be deselected. Toggling a single-language-only choice in multi leaves other selections intact. Clear all selections for unrestricted detection.
- service/SvaramRecordingService.kt gates microphone access, uses a foreground notification and audio focus, and hands app sessions with a listener to Dart. Bubble and background sessions run natively. A generation check guards late delivery after cancellation or destruction. Atomic early delivery prevents duplicate insertion on completion. Android targets the editable field through the existing accessibility service. Manual copy remains available. No new permission or automatic clipboard path was added.

Debug the most recent sample in memory with SpeechDiagnostics.latest in Dart or NativeTranscriptionClient.latestDebugResult in Android. Compare raw with final before considering conversion changes. Debug metadata uses Speech and SwaramSpeech log tags. Do not collect logcat from real customers. The app does not write raw and final debug pairs to disk or send raw transcripts separately to the backend. Only the final text uses existing history preferences.

## I–J. Public recording benchmark

Source is [Google FLEURS](https://huggingface.co/datasets/google/fleurs), Conneau et al., [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The dev recordings were converted to mono PCM16 and joined across speakers with 200 ms gaps. English is en_us. Other speakers are from the Indian language sets. One case speeds up audio, one slows it down and one adds seeded noise. Four paired variants adjust individual speaker levels. These are read speech and constructed switches, not spontaneous bilingual dialogue. The two batches total 162.88 seconds. The real grant and request builder were used for one paid upload per fixture, followed by local replay of responses using the Flutter parser and formatter. No customer clips or phone audio were used.

| Measure | Original 10 cases | Level-matched 4-case subset |
| --- | ---: | ---: |
| HTTP failures | 0/10 | 0/4 |
| Median POST latency, excluding grant | 1840 ms | 1792.5 ms |
| Raw and formatted native WER | 44.91% | 56.67% |
| Raw CER | 30.02% | 40.99% |
| English reference tokens retained | 44/109 | 0/38 |
| Indic reference tokens retained | 76/107 | 39/52 |
| Raw Latin tokens preserved after conversion | 46/46 | 1/1 |
| Romanized token matches from reference input | 57/107 | 28/52 |
| Romanized token matches from ASR output | 44/107 | 24/52 |

These columns represent different case mixes. Compare matching IDs in [per-recording counts and metadata](speech-results.json). For ta-en the English retention was zero in both conditions. For te-en the matched result included speech represented in Telugu script. Hindi and Kannada had better results in their original paired clips. No model success guarantee follows from HTTP status.

Scores use NFC, case folding, removal of punctuation and tokenization on separators. WER and CER use edit distance over words and non-space code points respectively. Retention uses ordered longest common subsequences. Latin alphabetic and Indic-script words are proxies for language. For WER and CER the JSON pairs are errors and denominator. For retention they are matches and denominator. The Romanized spellings in tool/speech/roman.json were manually approximated from the public references for this review. They have no independent speaker validation. Alternative valid spellings count as mismatches. This is a regression baseline, not a validated human accuracy score.

### Reproduce

Use Python 3 with requests, Node 22, the API dependencies and the Flutter SDK. Use a fresh temporary folder. The live step spends provider quota. Do not run it on any dataset you lack permission to upload. For offline replay of a completed run, set SWARAM_PUBLIC_SPEECH_DIR to its directory and run only the final two commands from apps/mobile.

```powershell
# From apps/mobile
$env:SWARAM_PUBLIC_SPEECH_DIR = Join-Path $env:TEMP "swaram-public-new"
python tool/speech/fleurs.py $env:SWARAM_PUBLIC_SPEECH_DIR
# Add --matched above in another fresh folder for the paired subset.
Set-Location ../api
$env:SWARAM_RUN_LIVE = 'yes'
npm.cmd test -- speech-live
Remove-Item Env:SWARAM_RUN_LIVE
Set-Location ../mobile
flutter test test/speech_evaluation_test.dart
python tool/speech/score.py $env:SWARAM_PUBLIC_SPEECH_DIR
```

Run the optional Kotlin parity check after scoring. This uses the Flutter replay as a comparison oracle, not a human reference. Use a semicolon between both output folders on Windows when comparing both batches. Gradle may reuse results if the fixture list changes, so rerun the test task.

```powershell
# From apps/mobile
$env:SWARAM_REPLAY_DIRS = $env:SWARAM_PUBLIC_SPEECH_DIR
Set-Location android
.\gradlew.bat :app:testDebugUnitTest --rerun
```

Android and Flutter matched on 14 native and 14 Romanized outputs after the conversion tables were aligned. These replays exercise the formatter, not a real Android microphone session or network call from the bubble.

Automated coverage also lives in apps/api/tests/language-and-transliterate.test.ts, apps/mobile/test/{deepgram_upload,mixed_speech,speech_language,speech_evaluation}_test.dart and Android SvaramNativeLogicTest.kt. The opt-in test is apps/api/tests/speech-live.test.ts.

Before rollout, compare consented same-speaker spontaneous switching with matched references and independently reviewed romanizations. Exercise short first syllables, noisy rooms, Bluetooth route changes, app switching, interruptions, cancellation, phone microphone capture, clipboard and editable-field insertion on the paired client and server. Verify quota reconciliation and lifecycle cleanup. Do not infer device performance from these files.

### Local checks

70 Flutter tests, 44 offline API tests and 25 native Android tests passed. The paid API test was skipped in routine regression and run separately for each of the two public batches. API typechecking and production build succeeded. Android release lint reported 0 errors and 88 warnings. The bundle signature matched the upload certificate. Six 64-bit native libraries passed ELF alignment checks. This build was neither installed on a phone nor deployed. An older service that responds with different recognition parameters will be rejected before audio upload.
