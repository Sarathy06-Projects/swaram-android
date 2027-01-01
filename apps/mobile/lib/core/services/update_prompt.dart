import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

/// Play determines availability for this user's account and release track.
class UpdatePrompt {
  static bool _checked = false;

  static Future<void> check(BuildContext context) async {
    if (_checked) return;
    _checked = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (!context.mounted ||
          info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }
      final update = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isDismissible: true,
        enableDrag: true,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.system_update_rounded, size: 44),
                const SizedBox(height: 16),
                Text('A new Swaram update is available',
                    style: Theme.of(sheet).textTheme.titleLarge),
                const SizedBox(height: 12),
                const Text('Get the latest improvements from Google Play. You can also continue with your current version.'),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(sheet, true),
                  child: const Text('Update on Google Play'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(sheet, false),
                  child: const Text('Later'),
                ),
              ],
            ),
          ),
        ),
      );
      if (update != true) return;
      final opened = await launchUrl(
        Uri.parse('market://details?id=com.swaram.voiceapp'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=com.swaram.voiceapp'),
            mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // Offline and sideloaded installs must remain usable.
    }
  }
}
