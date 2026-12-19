import 'package:flutter/material.dart';

Future<bool> confirmAccessibility(BuildContext context,
    {bool requiredForSetup = false}) async {
  final setupNote = requiredForSetup
      ? 'Accessibility is required to finish initial setup. Some payment apps may block payments while Accessibility is enabled. You can turn access off after setup in Android settings.'
      : 'This is optional. Some payment apps may block payments while Accessibility is enabled. You can copy text manually or turn access off in Android settings.';
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Allow automatic insertion?'),
          content: SingleChildScrollView(
            child: Text(
              'Android Accessibility lets Swaram inspect window information, focused text fields and selections in other apps. Swaram uses this on your device to show the microphone bubble and insert text you dictate.\n\n'
              'Your recorded audio goes to Deepgram for transcription. Swaram receives the transcript and saves it to your history when enabled.\n\n'
              '$setupNote',
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('No thanks')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Agree and continue')),
          ],
        ),
      ) ??
      false;
}
