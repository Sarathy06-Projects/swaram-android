# Swaram Play release checklist

## Play Console declarations

Before accepting the Developer Program Policies declaration, review the current Play policies against the uploaded bundle and complete all App content forms. In particular, verify the AccessibilityService disclosure and consent, microphone foreground service declaration, Data safety answers, account deletion, app access instructions, and store listing. The sign-in and Settings screens link to the website Privacy Policy and Terms. Deploy the website pages first, then check the live links from a Play-installed build.

Accept Play App Signing in Play Console for `com.swaram.voiceapp`, upload a release AAB signed with the upload key, and use the Play app signing certificate SHA-1 for the Android OAuth client. The upload key and Play app signing key can have different certificates.

The account owner must review the US export laws declaration, including the app's encryption and any applicable export requirements, before accepting it. Source code alone cannot establish that legal attestation.

## Local signing

The Android app reads an existing `apps/mobile/android/key.properties` first, then `~/.swaram-play/key.properties`. The upload keystore is `~/.swaram-play/upload.p12` with alias `upload`. Keep the keystore and the passwords in separate encrypted backups. The PEM file contains the public certificate. Never upload the private key as an app asset or commit the properties file.

Use Play App Signing. Register the **Play app signing** SHA-1 for the Android OAuth client with package `com.swaram.voiceapp`. The local upload certificate is different. Configure the web OAuth client ID on the API and in the Flutter build. Confirm Google sign-in on a Play-installed build.

## Build and review

From `apps/api` run `npm run typecheck`, `npm test`, then `npm run build`. Deploy the tested API separately after checking the environment and [billing setup](PLAY_BILLING.md).

From `apps/mobile` in PowerShell, set the public OAuth web client ID in `GOOGLE_SERVER_CLIENT_ID` before building.

```powershell
if (-not $env:GOOGLE_SERVER_CLIENT_ID) { throw 'Set the public Google OAuth web client ID.' }
flutter pub get
flutter test
flutter build appbundle --release --dart-define="GOOGLE_SERVER_CLIENT_ID=$env:GOOGLE_SERVER_CLIENT_ID"
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
```

Check the signer against the upload certificate. Version code and name come from pubspec.yaml. Increment the build number before uploading another artifact to the same application. Verify [target SDK](https://support.google.com/googleplay/android-developer/answer/11926878), [16 KB compatibility](https://developer.android.com/guide/practices/page-sizes), and the Play pre-launch report.

## Play sign-in check

On Windows with one arm64 test phone connected, run `python tool/check_play_login.py` from apps/mobile. Compare the printed version with the intended track. In Google Cloud project 938279561838 verify a separate Android client for each Play signer and package com.swaram.voiceapp. Keep local and upload clients separate. Match the embedded ID to the Web application client and production GOOGLE_CLIENT_ID. The script cannot read Cloud registrations. Before promotion, sign in from the actual Play update and confirm the authenticated dashboard persists after restart.

## Before publishing

- Supply working [privacy](https://swaram.resonance.org.in/privacy.html), [terms](https://swaram.resonance.org.in/terms.html), [support](mailto:projects.sarathy@gmail.com) and [external account deletion](https://swaram.resonance.org.in/delete-account.html) destinations. Check [account deletion](https://support.google.com/googleplay/android-developer/answer/13327111) both on the web and in Settings, including failed requests and cancellation of recurring payments.
- Complete Data safety, app access, target audience, ads and content rating declarations. Review Google identity, cloud transcripts, speech audio sent to Deepgram, purchases, crash reporting if enabled, notes on the device and deletion/retention. Check processor terms before making audio retention claims.
- Submit the [AccessibilityService declaration](https://support.google.com/googleplay/android-developer/answer/10964491) and show the disclosure, opt-in, text insertion, and manual copy alternative in the review video. Test with Accessibility declined. Verify the floating app permission, [microphone foreground service](https://support.google.com/googleplay/android-developer/answer/13392821), notification, and cancellation on current Android devices.
- Check the listing, store icon, feature graphic, screenshots, support details, territories, prices and testing eligibility in Play Console. Complete required testing before requesting production access.
- Test real Google sign-in, all plan states, low balance, network interruption, repeated Restore, quota boundaries, and clock rollover. Reconcile charges against Deepgram usage. The direct-upload flow still relies on client completion and provider duration when available. It does not reserve minutes before upload. Monitor abandoned jobs and simultaneous recordings before selling paid time.
