import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../app/providers.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/services/legal_links.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../../shared/widgets/menu_style.dart';
import '../authentication/auth_controller.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../permissions/accessibility_consent.dart';
import '../usage/usage_controller.dart';
import '../widgets/widget_bridge.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool _bubbleActive = false;
  bool _copyBubble = false;
  bool _pendingCopy = false;
  bool _switchingCopy = false;
  bool _pendingEnableBubbleAfterResume = false;
  StreamSubscription<Map<String, dynamic>>? _overlaySub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_loadBubbleState);
    _overlaySub =
        ref.read(nativeBridgeProvider).recordingEvents.listen((event) {
      final type = event['type'];
      if (!mounted) return;
      if (type == 'copy_bubble_disabled') {
        setState(() => _copyBubble = false);
      }
      if (type == 'overlay_disabled') {
        setState(() => _bubbleActive = false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Future.microtask(_syncPermissionsOnResume);
    }
  }

  Future<void> _syncPermissionsOnResume() async {
    await ref.read(permissionControllerProvider.notifier).refresh();
    if (!mounted) return;
    final perms = ref.read(permissionControllerProvider).snapshot;
    if (_pendingCopy) {
      _pendingCopy = false;
      if (perms.overlay) await _setCopyBubble(true);
      return;
    }
    if (_pendingEnableBubbleAfterResume) {
      _pendingEnableBubbleAfterResume = false;
      if (perms.overlay && perms.accessibility) {
        await ref
            .read(languagePreferencesProvider.notifier)
            .setFloatingEnabled(true);
        if (mounted) setState(() => _bubbleActive = true);
      } else {
        if (mounted) setState(() => _bubbleActive = false);
      }
    } else {
      await _loadBubbleState();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _overlaySub?.cancel();
    super.dispose();
  }

  Future<void> _accessibilitySettings({bool enableBubble = false}) async {
    final enabled =
        ref.read(permissionControllerProvider).snapshot.accessibility;
    if (enabled) {
      _pendingEnableBubbleAfterResume = false;
      final controller = ref.read(permissionControllerProvider.notifier);
      try {
        if (await ref
            .read(nativeBridgeProvider)
            .disableAccessibilityAssistant()) {
          for (var attempt = 0; attempt < 5; attempt++) {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            if (!mounted) return;
            await controller.refresh();
            if (!mounted ||
                !ref.read(permissionControllerProvider).snapshot.accessibility)
              return;
          }
        }
      } catch (_) {
        // Android settings remain available if the service is disconnected.
      }
      if (mounted) await controller.openAccessibilitySettings();
      return;
    }
    if (!await confirmAccessibility(context)) return;
    if (_copyBubble) await _setCopyBubble(false);
    if (!mounted) return;
    _pendingEnableBubbleAfterResume = enableBubble;
    await ref
        .read(permissionControllerProvider.notifier)
        .openAccessibilitySettings();
  }

  Future<void> _setCopyBubble(bool enabled) async {
    if (_switchingCopy) return;
    _pendingEnableBubbleAfterResume = false;
    final controller = ref.read(permissionControllerProvider.notifier);
    if (enabled && !ref.read(permissionControllerProvider).snapshot.overlay) {
      _pendingCopy = true;
      await controller.openOverlaySettings();
      return;
    }
    setState(() => _switchingCopy = true);
    try {
      await ref.read(nativeBridgeProvider).setCopyBubble(enabled);
      if (!mounted) return;
      setState(() {
        _copyBubble = enabled;
        _bubbleActive = false;
      });
      await controller.refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Could not change the bubble. Check Display over other apps.')),
        );
      }
    } finally {
      if (mounted) setState(() => _switchingCopy = false);
    }
  }

  Future<void> _loadBubbleState() async {
    try {
      final active = await ref.read(nativeBridgeProvider).isOverlayActive();
      final copy = await ref.read(nativeBridgeProvider).isCopyBubble();
      if (mounted) {
        setState(() {
          _copyBubble = copy;
          _bubbleActive = active && !copy;
        });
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
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();
    // final themeMode = ref.watch(themeModeProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? SvaramTheme.skyBorder : SvaramTheme.primaryBlueDark;
    final textSecondary = context.muted;
    final maxDurationText = usage.isPaid ? 'Up to 3 hours' : '2 min (Free)';

    return MenuScaffold(
        tab: SvaramNavTab.settings,
        body: LayoutBuilder(builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final narrow = box.maxWidth / scale < 300;
          final stackValues = box.maxWidth / scale < 340;
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              _ProfileCard(
                name: auth.session?.displayName ?? 'Swaram User',
                email: auth.session?.email ?? 'Not signed in',
                plan: usage.planName,
                narrow: narrow,
              ),
              _SectionLabel('VOICE PREFERENCES', textSecondary),
              _SettingsGroup(
                narrow: narrow,
                children: [
                  ListTile(
                    leading:
                        const MenuIcon(LucideIcons.languages, MenuTone.blue),
                    title: const Text('Speech & Language'),
                    subtitle: Text(langPrefs.summaryLine),
                    trailing: Icon(LucideIcons.chevronRight,
                        size: 18, color: context.muted),
                    onTap: () => context.push('/languages'),
                  ),
                  SwitchListTile(
                    secondary: const MenuIcon(LucideIcons.quote, MenuTone.gold),
                    title: const Text('Automatic punctuation'),
                    value: langPrefs.autoPunctuation,
                    onChanged: ref
                        .read(languagePreferencesProvider.notifier)
                        .setAutoPunctuation,
                  ),
                  ListTile(
                    leading: const MenuIcon(LucideIcons.timer, MenuTone.gray),
                    title: const Text('Recording duration limit'),
                    subtitle: stackValues ? Text(maxDurationText) : null,
                    trailing: stackValues
                        ? null
                        : Text(maxDurationText,
                            style: menuText(12, FontWeight.w600,
                                color: textSecondary)),
                  ),
                ],
              ),
              if (androidHomeWidgetEnabled &&
                  defaultTargetPlatform == TargetPlatform.android) ...[
                _SectionLabel('HOME SCREEN', textSecondary),
                _SettingsGroup(
                  narrow: narrow,
                  children: [
                    ListTile(
                      leading:
                          const MenuIcon(LucideIcons.layoutGrid, MenuTone.blue),
                      title: const Text('Widget settings'),
                      subtitle: const Text('Customize the dictation widget'),
                      trailing: Icon(LucideIcons.chevronRight,
                          size: 18, color: context.muted),
                      onTap: () => context.push('/settings/widget'),
                    ),
                  ],
                ),
              ],
              _SectionLabel('FLOATING ASSISTANT', textSecondary),
              _SettingsGroup(
                narrow: narrow,
                children: [
                  SwitchListTile(
                    key: const Key('copy_bubble'),
                    secondary: const MenuIcon(
                        LucideIcons.pictureInPicture2, MenuTone.blue),
                    title: const Text('Always-on bubble'),
                    subtitle: Text(_copyBubble
                        ? 'Dictation copies to your clipboard. Long-press a text field to paste. Drag the bubble to × to turn it off before payments.'
                        : 'Automatically copy transcripts instead of inserting text. Turns off Swaram Accessibility. Requires display over other apps.'),
                    value: _copyBubble,
                    onChanged: _switchingCopy ? null : _setCopyBubble,
                  ),
                  ...[
                    SwitchListTile(
                      secondary: const MenuIcon(
                          LucideIcons.pictureInPicture2, MenuTone.blue),
                      title: const Text('Auto-show floating bubble'),
                      subtitle: Text(
                        !perms.overlay
                            ? 'Overlay permission needed'
                            : (!perms.accessibility
                                ? 'Requires Accessibility, which may affect payment apps'
                                : 'Hidden in Google Pay and other supported payment apps'),
                      ),
                      value:
                          _bubbleActive && perms.overlay && perms.accessibility,
                      onChanged: (value) async {
                        if (value && !perms.overlay) {
                          _pendingEnableBubbleAfterResume = true;
                          await ref
                              .read(permissionControllerProvider.notifier)
                              .openOverlaySettings();
                          return;
                        }
                        if (value && !perms.accessibility) {
                          await _accessibilitySettings(enableBubble: true);
                          return;
                        }
                        if (!value) {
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
                    ListTile(
                      leading: const MenuIcon(
                          LucideIcons.accessibility, MenuTone.green),
                      key: const Key('settings_accessibility_tile'),
                      title: const Text('Accessibility assistant'),
                      subtitle: Text(perms.accessibility
                          ? 'Turn off before paying if Google Pay blocks UPI. This stops dictation and hides the bubble.'
                          : 'Optional. Some payment apps may block payments when this is enabled.'),
                      trailing: Switch(
                          value: perms.accessibility,
                          onChanged: (_) => _accessibilitySettings()),
                      onTap: () => _accessibilitySettings(),
                    ),
                  ],
                  if (perms.overlay)
                    ListTile(
                      leading:
                          const MenuIcon(LucideIcons.layers, MenuTone.blue),
                      title: const Text('Display over other apps'),
                      subtitle: const Text(
                          'If a payment app reports an overlay, turn this off in Android settings.'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: ref
                          .read(permissionControllerProvider.notifier)
                          .openOverlaySettings,
                    ),
                  SwitchListTile(
                    secondary:
                        const MenuIcon(LucideIcons.vibrate, MenuTone.purple),
                    title: const Text('Haptic feedback'),
                    value: langPrefs.hapticFeedback,
                    onChanged: ref
                        .read(languagePreferencesProvider.notifier)
                        .setHapticFeedback,
                  ),
                  SwitchListTile(
                    secondary: const MenuIcon(LucideIcons.bell, MenuTone.gold),
                    key: const Key('settings_push_notifications_tile'),
                    title: const Text('Notifications'),
                    subtitle:
                        Text(perms.notifications ? 'Enabled' : 'Disabled'),
                    value: perms.notifications,
                    onChanged: (enabled) async {
                      final controller =
                          ref.read(permissionControllerProvider.notifier);
                      if (!enabled ||
                          perms.notificationStatus ==
                              NotificationPermissionStatus.permanentlyDenied) {
                        await controller.openAppSettings();
                      } else {
                        await controller.requestNotifications();
                      }
                    },
                  ),
                ],
              ),
//               _SectionLabel('APPEARANCE', textSecondary),
//               _SettingsGroup(
//                 narrow: narrow,
//                 children: [
//                   ListTile(
//                     leading: narrow
//                         ? null
//                         : const MenuIcon(LucideIcons.contrast, MenuTone.blue),
//                     title: const Text('Theme'),
//                     trailing: DropdownButton<ThemeMode>(
//                       value: themeMode,
//                       borderRadius: BorderRadius.circular(16),
//                       style: Theme.of(context).textTheme.labelLarge!.copyWith(
//                           color: accent,
//                           fontWeight: FontWeight.w600,
//                           fontSize: 14),
//                       icon: Icon(LucideIcons.chevronDown,
//                           color: accent, size: 20),
//                       underline: const SizedBox.shrink(),
//                       items: const [
//                         DropdownMenuItem(
//                             value: ThemeMode.system, child: Text('System')),
//                         DropdownMenuItem(
//                             value: ThemeMode.light, child: Text('Light')),
//                         DropdownMenuItem(
//                             value: ThemeMode.dark, child: Text('Dark')),
//                       ],
//                       onChanged: (mode) {
//                         if (mode != null) {
//                           ref.read(themeModeProvider.notifier).state = mode;
//                         }
//                       },
//                     ),
//                   ),
//                 ],
//               ),
              _SectionLabel('PRIVACY & ACCOUNT', textSecondary),
              _SettingsGroup(
                narrow: narrow,
                children: [
                  ListTile(
                    title: const Text('Privacy Policy'),
                    trailing: Icon(LucideIcons.externalLink,
                        size: 18, color: context.muted),
                    onTap: () => LegalLinks.open(LegalLinks.privacy),
                  ),
                  ListTile(
                    title: const Text('Terms of Use'),
                    trailing: Icon(LucideIcons.externalLink,
                        size: 18, color: context.muted),
                    onTap: () => LegalLinks.open(LegalLinks.terms),
                  ),
                  ListTile(
                    title: const Text('Account deletion help'),
                    trailing: Icon(LucideIcons.externalLink,
                        size: 18, color: context.muted),
                    onTap: () => LegalLinks.open(LegalLinks.accountDeletion),
                  ),
                  ListTile(
                    leading: const MenuIcon(LucideIcons.history, MenuTone.blue),
                    title: const Text('Transcript history'),
                    subtitle: Text(
                      usage.isPaid
                          ? 'View full transcript archive'
                          : 'Last 5 transcripts kept on Free plan',
                    ),
                    trailing: Icon(LucideIcons.chevronRight,
                        size: 18, color: context.muted),
                    onTap: () => context.push('/history'),
                  ),
                  SwitchListTile(
                    secondary:
                        const MenuIcon(LucideIcons.bookmark, MenuTone.green),
                    title: const Text('Save transcription history'),
                    subtitle: const Text('Audio is never stored permanently'),
                    value: langPrefs.historyEnabled,
                    onChanged: ref
                        .read(languagePreferencesProvider.notifier)
                        .setHistoryEnabled,
                  ),
                  ListTile(
                    leading: const MenuIcon(LucideIcons.trash2, MenuTone.gray),
                    title: const Text('Clear transcription history'),
                    onTap: _clearHistory,
                  ),
                  ListTile(
                    leading: const MenuIcon(LucideIcons.logOut, MenuTone.gray),
                    title: const Text('Sign out'),
                    onTap: () async {
                      await ref.read(authControllerProvider.notifier).signOut();
                      if (context.mounted) context.go('/sign-in');
                    },
                  ),
                  ListTile(
                    leading: narrow
                        ? null
                        : Icon(LucideIcons.userMinus,
                            size: 21,
                            color: isDark
                                ? const Color(0xffff9393)
                                : const Color(0xffbc2836)),
                    title: Text(
                      'Delete account',
                      style: TextStyle(
                          color: isDark
                              ? const Color(0xffff9393)
                              : const Color(0xffbc2836)),
                    ),
                    onTap: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete account?'),
                          content: const Text(
                            'This permanently deletes your Swaram profile, preferences, and transcript history. Notes stored on this device remain. Deleting your account does not cancel Google Play billing. Cancel any subscription in Google Play first.',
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
                        try {
                          await ref
                              .read(authControllerProvider.notifier)
                              .deleteAccount();
                          if (context.mounted) context.go('/onboarding');
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(
                              content: Text(
                                  'Could not confirm account deletion. Check your connection and try again.'),
                            ));
                          }
                        }
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Center(
                child: Column(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        'assets/images/swaram_logo.png',
                        width: 32,
                        height: 32,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Swaram · Your voice. Everywhere.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }));
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(
      {required this.name,
      required this.email,
      required this.plan,
      required this.narrow});
  final String name, email, plan;
  final bool narrow;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: context.line)),
      child: InkWell(
          onTap: () => context.push('/subscription'),
          child: Padding(
              padding: const EdgeInsets.all(17),
              child: Row(children: [
                if (!narrow) ...[
                  const MenuIcon(LucideIcons.userRound, MenuTone.blue,
                      size: 48),
                  const SizedBox(width: 12)
                ],
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(name,
                                style: menuText(16, FontWeight.w600,
                                    color: context.ink)),
                            MenuBadge(plan, tone: MenuTone.gold),
                          ]),
                      const SizedBox(height: 4),
                      Text(email,
                          style: menuText(14, FontWeight.w500,
                              color: context.muted)),
                    ])),
                const SizedBox(width: 8),
                Icon(LucideIcons.chevronRight, size: 18, color: context.muted),
              ]))),
    );
  }
}

class _SettingDetail extends StatelessWidget {
  const _SettingDetail(this.text, {required this.action});
  final String text;
  final String? action;
  @override
  Widget build(BuildContext context) {
    if (action == null) return Text(text);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(text),
      const SizedBox(height: 4),
      Text(action!,
          style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Theme.of(context).brightness == Brightness.dark
                  ? SvaramTheme.skyBorder
                  : SvaramTheme.primaryBlueDark)),
    ]);
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title, this.color);
  final String title;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Semantics(
            header: true,
            child: Text(title,
                style: menuText(12, FontWeight.w600, color: color))),
      );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.narrow, required this.children});
  final bool narrow;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final stroke = context.line;
    final inset = narrow ? 12.0 : 16.0;
    return Material(
      color: dark ? SvaramTheme.darkSurface : Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: stroke)),
      clipBehavior: Clip.antiAlias,
      child: ListTileTheme(
        data: ListTileThemeData(
          contentPadding: EdgeInsets.symmetric(horizontal: inset),
          minTileHeight: 72,
          minVerticalPadding: 16,
          minLeadingWidth: 20,
          horizontalTitleGap: 12,
          iconColor: dark ? SvaramTheme.skyBorder : SvaramTheme.primaryBlueDark,
          titleTextStyle: menuText(16, FontWeight.w600,
              color: context.ink, height: 22 / 16),
          subtitleTextStyle:
              menuText(14, FontWeight.w500, color: context.muted),
        ),
        child: Column(children: [
          for (final (index, tile) in children.indexed) ...[
            if (index > 0)
              Divider(height: 1, thickness: 1, color: stroke, indent: 0),
            tile,
          ]
        ]),
      ),
    );
  }
}
