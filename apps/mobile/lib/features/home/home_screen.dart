import '../../app/providers.dart';
import '../../core/services/update_prompt.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/widgets/menu_style.dart'
    show menuBackground, menuLine, menuInk, MenuIcon, MenuTone;
import '../../core/permissions/permission_state.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../languages/languages_controller.dart';
import '../notifications/notifications_controller.dart';
import '../permissions/permission_controller.dart';
import '../recording/dictation_controller.dart';
import '../recording/processing_overlay.dart';
import '../usage/usage_controller.dart';
import '../widgets/widget_bridge.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.widgetRecordRequest});

  final String? widgetRecordRequest;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static bool _autoPromptedNotifications = false;
  int? _selectedDayIndex;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdatePrompt.check(context);
    });
    _scheduleWidgetRecording();
    Future.microtask(() async {
      await ref.read(permissionControllerProvider.notifier).refresh();
      final snap = ref.read(permissionControllerProvider).snapshot;
      if (mounted &&
          widget.widgetRecordRequest == null &&
          !snap.notifications &&
          snap.notificationStatus !=
              NotificationPermissionStatus.permanentlyDenied &&
          !_autoPromptedNotifications) {
        _autoPromptedNotifications = true;
        await ref
            .read(permissionControllerProvider.notifier)
            .requestNotifications();
      }
      await ref.read(languagePreferencesProvider.notifier).loadFromServer();
      await ref.read(notificationsControllerProvider.notifier).refresh();
    });
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.widgetRecordRequest != widget.widgetRecordRequest) {
      _scheduleWidgetRecording();
    }
  }

  void _scheduleWidgetRecording() {
    if (widget.widgetRecordRequest == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (!await const WidgetBridge().takeRecordRequest() || !mounted) return;
      final phase = ref.read(dictationControllerProvider).phase;
      await _handleRecordAction(phase);
    });
  }

  Future<void> _handleRecordAction(DictationPhase phase) async {
    if (phase == DictationPhase.recording || phase == DictationPhase.paused) {
      context.go('/recording');
      return;
    }

    await ref.read(permissionControllerProvider.notifier).refresh();
    if (!mounted) return;
    final currentPerms = ref.read(permissionControllerProvider).snapshot;
    if (!currentPerms.microphone) {
      await ref.read(permissionControllerProvider.notifier).requestMicrophone();
      if (!mounted) return;
      final latest = ref.read(permissionControllerProvider).snapshot;
      if (!latest.microphone) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Microphone permission is required to start speaking.',
            ),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => ref
                  .read(permissionControllerProvider.notifier)
                  .openAppSettings(),
            ),
          ),
        );
        return;
      }
    }

    await ref.read(dictationControllerProvider.notifier).startDictation();
  }

//   void _toggleTheme(BuildContext context) {
//     final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;
//     ref.read(themeModeProvider.notifier).state =
//         isCurrentlyDark ? ThemeMode.light : ThemeMode.dark;
//   }

  @override
  Widget build(BuildContext context) {
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();
    final langPrefs = ref.watch(languagePreferencesProvider);
    final phase = ref.watch(dictationControllerProvider.select((s) => s.phase));
    final notifications = ref.watch(notificationsControllerProvider);

    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == DictationPhase.recording ||
          next.phase == DictationPhase.paused) {
        context.go('/recording');
      } else if (next.phase == DictationPhase.completed ||
          next.phase == DictationPhase.error) {
        context.go('/result');
      }
    });

    final weeklyDays = usage.resolvedWeeklyActivity;
    final maxSeconds =
        weeklyDays.fold<int>(0, (m, d) => math.max(m, d.seconds));
    return ProcessingOverlay(
      active: phase == DictationPhase.processing,
      child: Scaffold(
        backgroundColor: menuBackground,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: SvaramTheme.primaryBlue,
            onRefresh: () async {
              ref.invalidate(usageSummaryProvider);
              await ref.read(permissionControllerProvider.notifier).refresh();
              await ref
                  .read(notificationsControllerProvider.notifier)
                  .refresh();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              children: [
                Center(
                    child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: DefaultTextStyle.merge(
                      style: const TextStyle(fontFamily: 'Inter'),
                      child: Column(children: [
                        _HomeHeader(hasUnread: notifications.unreadCount > 0),
                        const SizedBox(height: 14),
                        _HeroSkyRecordingCard(
                          languageLabel: langPrefs.isAutoMode &&
                                  langPrefs.preferredLanguageHints.isEmpty
                              ? 'Multilingual · Auto-detect'
                              : langPrefs.compactBadge,
                          onLanguageTap: () => context.push('/languages'),
                          onRecordTap: () =>
                              _handleRecordAction(phase),
                        ),
                        const SizedBox(height: 12),
                        _WeeklyActivityCard(
                          totalMinutes: usage.weeklyTotalMinutes,
                          days: weeklyDays,
                          maxSeconds: maxSeconds,
                          selectedIndex: _selectedDayIndex,
                          onSelectDay: (idx) => setState(() =>
                              _selectedDayIndex =
                                  _selectedDayIndex == idx ? null : idx),
                        ),
                        const SizedBox(height: 12),
                        const _HomeBubbleControl(),
                      ])),
                )),
              ],
            ),
          ),
        ),
        bottomNavigationBar:
            const SvaramBottomNav(currentTab: SvaramNavTab.home),
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.hasUnread});
  final bool hasUnread;

  @override
  Widget build(BuildContext context) => Row(children: [
        Image.asset(
          'assets/images/swaram_logo.png',
          width: 36,
          height: 36,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 10),
        const Expanded(
            child: Text.rich(
                TextSpan(text: 'Swaram', children: [
                  TextSpan(
                      text: '.', style: TextStyle(color: Color(0xffffbf00))),
                ]),
                style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                    height: 32 / 24,
                    letterSpacing: -0.8,
                    color: Colors.black))),
        IconButton(
          key: const Key('home_notifications_button'),
          tooltip: hasUnread ? 'Notifications, unread' : 'Notifications',
          onPressed: () => context.push('/notifications'),
          padding: const EdgeInsets.all(4),
          icon: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: menuLine)),
              child: Center(
                  child: Badge(
                      isLabelVisible: hasUnread,
                      backgroundColor: SvaramTheme.badgeRed,
                      child: const Icon(LucideIcons.bell,
                          size: 18, color: menuInk)))),
        )
      ]);
}

class _HeroSkyRecordingCard extends StatelessWidget {
  const _HeroSkyRecordingCard({
    required this.languageLabel,
    required this.onLanguageTap,
    required this.onRecordTap,
  });

  final String languageLabel;
  final VoidCallback onLanguageTap, onRecordTap;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: SvaramTheme.primaryBlueLight,
          image: const DecorationImage(
              image: AssetImage('assets/images/home_sky_card.png'),
              fit: BoxFit.cover),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xff98d5ff)),
        ),
        child: Column(children: [
          GestureDetector(
            key: const Key('home_language_pill'),
            behavior: HitTestBehavior.opaque,
            onTap: onLanguageTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: const ShapeDecoration(
                  shape: StadiumBorder(), color: SvaramTheme.primaryBlueLight),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(LucideIcons.languages,
                    size: 14, color: SvaramTheme.primaryBlueDeep),
                const SizedBox(width: 5),
                Flexible(
                    child: Text(languageLabel,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w500,
                            color: SvaramTheme.primaryBlueDeep))),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const RadialGradient(
                  radius: 1.15, colors: [Color(0xbbe0f9ff), Color(0x00dcf6ff)]),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const _WaveformGroup(
                  heights: [12, 20, 28, 16],
                  opacities: [0.4, 0.6, 0.8, 0.55],
                  barColor: SvaramTheme.primaryBlueWave),
              const SizedBox(width: 16),
              Semantics(
                  button: true,
                  label: 'Dictate',
                  child: GestureDetector(
                    key: const Key('home_mic_circle_button'),
                    onTap: onRecordTap,
                    child: CircleAvatar(
                        radius: 30,
                        backgroundColor: Colors.black,
                        child: Image.asset('assets/images/swaram_logo_nobg.png',
                            width: 42, height: 42)),
                  )),
              const SizedBox(width: 16),
              const _WaveformGroup(
                  heights: [16, 28, 20, 12],
                  opacities: [0.55, 0.8, 0.6, 0.4],
                  barColor: SvaramTheme.primaryBlueWave),
            ]),
          ),
          const SizedBox(height: 16),
          const Text('Tap to dictate anything.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w400,
                  color: Colors.black)),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('home_start_recording_button'),
            onPressed: onRecordTap,
            style: FilledButton.styleFrom(
                shape: const StadiumBorder(),
                backgroundColor: const Color(0xff18181b),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 20 / 14)),
            child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.audioLines, size: 16, color: Colors.white),
                  SizedBox(width: 8),
                  Flexible(
                      child:
                          Text('Start recording', textAlign: TextAlign.center)),
                ]),
          ),
        ]),
      );
}

class _WaveformGroup extends StatelessWidget {
  const _WaveformGroup({
    required this.heights,
    required this.opacities,
    required this.barColor,
  });

  final List<double> heights;
  final List<double> opacities;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < heights.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Container(
            width: 4,
            height: heights[i],
            decoration: BoxDecoration(
              color: barColor.withValues(alpha: opacities[i]),
              borderRadius: BorderRadius.circular(9999),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeeklyActivityCard extends StatelessWidget {
  const _WeeklyActivityCard({
    required this.totalMinutes,
    required this.days,
    required this.maxSeconds,
    required this.selectedIndex,
    required this.onSelectDay,
  });

  final int totalMinutes;
  final List<WeeklyActivityDay> days;
  final int maxSeconds;
  final int? selectedIndex;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    const textPrimary = Color(0xff18181b);
    const textSecondary = Color(0xff575551);
    final selectedDay = selectedIndex != null && selectedIndex! < days.length
        ? days[selectedIndex!]
        : null;
    final rightSummary = selectedDay != null
        ? (selectedDay.seconds >= 60
            ? '${selectedDay.minutes} min'
            : '${selectedDay.seconds} sec')
        : '$totalMinutes min total';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: menuLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 6,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Weekly activity',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          height: 22 / 16,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        'Minutes dictated per day',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.1,
                          height: 16 / 12,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    rightSummary,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      height: 18 / 13,
                      color: SvaramTheme.primaryBlue,
                    ),
                  ),
                ],
              )),
          const SizedBox(height: 16),
          SizedBox(
            height: 96 + MediaQuery.textScalerOf(context).scale(12) * 16 / 12,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelectDay(i),
                      child: _DayBarColumn(
                        key: ValueKey('home_day_$i'),
                        day: days[i],
                        maxSeconds: maxSeconds,
                        isHighlighted: i == selectedIndex,
                        activeColor: SvaramTheme.primaryBlue,
                        inactiveColor: days[i].seconds == 0
                            ? menuLine
                            : const Color(0xff333333),
                        activeLabelColor: textPrimary,
                        inactiveLabelColor: textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayBarColumn extends StatelessWidget {
  const _DayBarColumn({
    super.key,
    required this.day,
    required this.maxSeconds,
    required this.isHighlighted,
    required this.activeColor,
    required this.inactiveColor,
    required this.activeLabelColor,
    required this.inactiveLabelColor,
  });

  final WeeklyActivityDay day;
  final int maxSeconds;
  final bool isHighlighted;
  final Color activeColor;
  final Color inactiveColor;
  final Color activeLabelColor;
  final Color inactiveLabelColor;

  @override
  Widget build(BuildContext context) {
    final double barHeight;
    if (maxSeconds <= 0) {
      barHeight = 8.0;
    } else if (day.seconds <= 0) {
      barHeight = 8.0;
    } else {
      final ratio = (day.seconds / maxSeconds).clamp(0.15, 1.0);
      barHeight = 24.0 + ratio * 58.0; // max 82px matching Figma
    }

    final useActive = isHighlighted;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 20,
          height: barHeight,
          decoration: BoxDecoration(
            color: useActive ? activeColor : inactiveColor,
            borderRadius: BorderRadius.circular(9999),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          day.dayLabel,
          style: TextStyle(
            fontSize: 12,
            fontWeight: useActive ? FontWeight.w600 : FontWeight.w500,
            height: 16 / 12,
            color: useActive ? activeLabelColor : inactiveLabelColor,
          ),
        ),
      ],
    );
  }
}

class _HomeBubbleControl extends ConsumerStatefulWidget {
  const _HomeBubbleControl();
  @override
  ConsumerState<_HomeBubbleControl> createState() => _HomeBubbleControlState();
}

class _HomeBubbleControlState extends ConsumerState<_HomeBubbleControl>
    with WidgetsBindingObserver {
  bool enabled = false, pending = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  Future<void> refresh() async {
    try {
      final v = await ref.read(nativeBridgeProvider).isCopyBubble();
      if (mounted) setState(() => enabled = v);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) async {
    if (s != AppLifecycleState.resumed) return;
    await ref.read(permissionControllerProvider.notifier).refresh();
    if (!mounted) return;
    if (pending) {
      pending = false;
      if (ref.read(permissionControllerProvider).snapshot.overlay) {
        await toggle(true);
      }
    }
    await refresh();
  }

  Future<void> toggle(bool v) async {
    final controller = ref.read(permissionControllerProvider.notifier);
    if (v && !ref.read(permissionControllerProvider).snapshot.overlay) {
      pending = true;
      await controller.openOverlaySettings();
      return;
    }
    try {
      await ref.read(nativeBridgeProvider).setCopyBubble(v);
      await refresh();
      await controller.refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Check display over other apps permission.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE5E7EB))),
      child: Material(color: Colors.transparent, child: SwitchListTile(
          secondary:
              const MenuIcon(LucideIcons.pictureInPicture2, MenuTone.blue),
          title: const Text('Always-on bubble'),
          subtitle: const Text(
              'Copy dictation for pasting. No Accessibility needed.'),
          value: enabled,
          onChanged: toggle)));
}
