import 'package:flutter/material.dart';

Future<bool> confirmAccessibility(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Allow automatic insertion?'),
          content: SingleChildScrollView(
            child: Text(
              'Android Accessibility lets Swaram inspect window information, focused text fields and selections in other apps. Swaram uses this on your device to show the microphone bubble and insert text you dictate.\n\n'
              'This is optional. Swaram hides the bubble in Google Pay, but some payment apps may still block payments while Accessibility is on. If payments are affected, turn off Accessibility assistant and use Always-on bubble for copying and pasting.',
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
