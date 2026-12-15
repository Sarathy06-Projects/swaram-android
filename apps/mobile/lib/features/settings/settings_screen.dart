import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/providers.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../authentication/auth_controller.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../usage/usage_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _bubbleActive = false;
  StreamSubscription<Map<String, dynamic>>? _overlaySub;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadBubbleState);
    _overlaySub = ref.read(nativeBridgeProvider).recordingEvents.listen((event) {
      final type = event['type'];
      if (!mounted) return;
      if (type == 'overlay_shown') {
        setState(() => _bubbleActive = true);
      } else if (type == 'overlay_hidden') {
        setState(() => _bubbleActive = false);
      }
    });
  }

  @override
  void dispose() {
    _overlaySub?.cancel();
    super.dispose();
  }

  Future<void> _loadBubbleState() async {
    try {
      final active = await ref.read(nativeBridgeProvider).isOverlayActive();
      if (mounted) {
        setState(() => _bubbleActive = active);
      }
    } catch (_) {}
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all history?'),
        content: const Text(
          'This permanently deletes all saved transcripts while preserving your remaining monthly minutes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Clear all',
              style: TextStyle(color: SvaramTheme.dangerRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(apiClientProvider).delete('/api/transcription/history');
      ref.invalidate(transcriptHistoryProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transcription history cleared')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to clear history right now')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final langPrefs = ref.watch(languagePreferencesProvider);
    final permState = ref.watch(permissionControllerProvider);
    final perms = permState.snapshot;
    final usage =
        ref.watch(usageSummaryProvider).valueOrNull ?? const UsageSummaryModel.freeDefaults();
    final themeMode = ref.watch(themeModeProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final maxDurationText = usage.planName == 'Pro' ? '5 min (Pro)' : '2 min (Free)';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: SvaramTheme.primaryPurple.withValues(alpha: 0.14),
                  child: const Icon(Icons.person_rounded, color: SvaramTheme.primaryPurple),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        auth.session?.displayName ?? 'Svaram User',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        auth.session?.email ?? 'Not signed in',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => context.push('/subscription'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      usage.planName,
                      style: const TextStyle(
                        color: SvaramTheme.primaryPurple,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel('VOICE PREFERENCES', textSecondary),
          _SettingsGroup(
            cardColor: cardColor,
            borderColor: borderColor,
            children: [
              ListTile(
                title: const Text('Speech & Language'),
                subtitle: Text(langPrefs.summaryLine),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/languages'),
              ),
              Divider(height: 1, color: borderColor),
              SwitchListTile(
                title: const Text('Automatic language detection'),
                value: langPrefs.isAutoMode,
                activeThumbColor: SvaramTheme.primaryPurple,
                onChanged: (enabled) {
                  final controller =
                      ref.read(languagePreferencesProvider.notifier);
                  if (enabled) {
                    controller.selectAutoMode();
                  } else {
                    controller.selectFixedLanguage(langPrefs.lastFixedLanguage);
                  }
                },
              ),
              Divider(height: 1, color: borderColor),
              SwitchListTile(
                title: const Text('Automatic punctuation'),
                value: langPrefs.autoPunctuation,
                activeThumbColor: SvaramTheme.primaryPurple,
                onChanged: ref
                    .read(languagePreferencesProvider.notifier)
                    .setAutoPunctuation,
              ),
              Divider(height: 1, color: borderColor),
              ListTile(
                title: const Text('Recording duration limit'),
                trailing: Text(
                  maxDurationText,
                  style: TextStyle(color: textSecondary, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionLabel('FLOATING ASSISTANT', textSecondary),
          _SettingsGroup(
            cardColor: cardColor,
            borderColor: borderColor,
            children: [
              SwitchListTile(
                title: const Text('Enable bubble'),
                subtitle: Text(
                  perms.overlay ? 'Display above other apps' : 'Overlay permission needed',
                ),
                value: _bubbleActive && perms.overlay,
                activeThumbColor: SvaramTheme.primaryPurple,
                onChanged: (value) async {
                  if (!perms.overlay) {
                    context.push('/permissions');
                    return;
                  }
                  if (value) {
                    await ref
                        .read(permissionControllerProvider.notifier)
                        .showOverlayBubble();
                  } else {
                    await ref
                        .read(permissionControllerProvider.notifier)
                        .hideOverlayBubble();
                  }
                  await ref
                      .read(languagePreferencesProvider.notifier)
                      .setFloatingEnabled(value);
                  if (mounted) setState(() => _bubbleActive = value);
                },
              ),
              Divider(height: 1, color: borderColor),
              SwitchListTile(
                title: const Text('Haptic feedback'),
                value: langPrefs.hapticFeedback,
                activeThumbColor: SvaramTheme.primaryPurple,
                onChanged: ref
                    .read(languagePreferencesProvider.notifier)
                    .setHapticFeedback,
              ),
              Divider(height: 1, color: borderColor),
              ListTile(
                title: const Text('Svaram keyboard status'),
                trailing: Text(
                  perms.keyboardSelected
                      ? 'Active'
                      : (perms.keyboardEnabled ? 'Enabled' : 'Setup needed'),
                  style: TextStyle(
                    color: perms.keyboardSelected
                        ? SvaramTheme.successGreen
                        : (perms.keyboardEnabled
                            ? SvaramTheme.infoBlue
                            : SvaramTheme.warningOrange),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => context.push('/permissions'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionLabel('APPEARANCE', textSecondary),
          _SettingsGroup(
            cardColor: cardColor,
            borderColor: borderColor,
            children: [
              ListTile(
                title: const Text('Theme'),
                trailing: DropdownButton<ThemeMode>(
                  value: themeMode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                  ],
                  onChanged: (mode) {
                    if (mode != null) {
                      ref.read(themeModeProvider.notifier).state = mode;
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _SectionLabel('PRIVACY & ACCOUNT', textSecondary),
          _SettingsGroup(
            cardColor: cardColor,
            borderColor: borderColor,
            children: [
              ListTile(
                title: const Text('Transcript history'),
                subtitle: Text(
                  usage.planName == 'Pro'
                      ? 'View full transcript archive'
                      : 'Last 5 transcripts kept on Free plan',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/history'),
              ),
              Divider(height: 1, color: borderColor),
              SwitchListTile(
                title: const Text('Save transcription history'),
                subtitle: const Text('Audio is never stored permanently'),
                value: langPrefs.historyEnabled,
                activeThumbColor: SvaramTheme.primaryPurple,
                onChanged: ref
                    .read(languagePreferencesProvider.notifier)
                    .setHistoryEnabled,
              ),
              Divider(height: 1, color: borderColor),
              ListTile(
                title: const Text('Clear transcription history'),
                onTap: _clearHistory,
              ),
              Divider(height: 1, color: borderColor),
              ListTile(
                title: const Text('Sign out'),
                onTap: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go('/sign-in');
                },
              ),
              Divider(height: 1, color: borderColor),
              ListTile(
                title: const Text(
                  'Delete account',
                  style: TextStyle(color: SvaramTheme.dangerRed),
                ),
                onTap: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete account?'),
                      content: const Text(
                        'This permanently deletes your Svaram profile, preferences, and transcript history.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await ref.read(authControllerProvider.notifier).deleteAccount();
                    if (context.mounted) context.go('/onboarding');
                  }
                },
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: const SvaramBottomNav(currentTab: SvaramNavTab.settings),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title, this.color);

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: color,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.cardColor,
    required this.borderColor,
    required this.children,
  });

  final Color cardColor;
  final Color borderColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}
