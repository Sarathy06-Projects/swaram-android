import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/providers.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../languages/languages_controller.dart';
import '../notifications/notifications_controller.dart';
import '../permissions/permission_controller.dart';
import '../recording/dictation_controller.dart';
import '../usage/usage_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static bool _autoPromptedNotifications = false;
  int? _selectedDayIndex;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage('assets/images/home_sky_card.png'), context);
    precacheImage(
      const AssetImage('assets/images/home_sky_dark_card.png'),
      context,
    );
    precacheImage(const AssetImage('assets/images/swaram_logo.png'), context);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(permissionControllerProvider.notifier).refresh();
      final snap = ref.read(permissionControllerProvider).snapshot;
      if (mounted &&
          !snap.notifications &&
          snap.notificationStatus != NotificationPermissionStatus.permanentlyDenied &&
          !_autoPromptedNotifications) {
        _autoPromptedNotifications = true;
        await ref.read(permissionControllerProvider.notifier).requestNotifications();
      }
      await ref.read(languagePreferencesProvider.notifier).loadFromServer();
      await ref.read(notificationsControllerProvider.notifier).refresh();
    });
  }

  Future<void> _handleRecordAction(
    DictationPhase phase,
    PermissionSnapshot perms,
  ) async {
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
              onPressed: () =>
                  ref.read(permissionControllerProvider.notifier).openAppSettings(),
            ),
          ),
        );
        return;
      }
    }

    await ref.read(dictationControllerProvider.notifier).startDictation();
  }

  void _toggleTheme(BuildContext context) {
    final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;
    ref.read(themeModeProvider.notifier).state =
        isCurrentlyDark ? ThemeMode.light : ThemeMode.dark;
  }

  @override
  Widget build(BuildContext context) {
    final permState = ref.watch(permissionControllerProvider);
    final perms = permState.snapshot;
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();
    final langPrefs = ref.watch(languagePreferencesProvider);
    final dictation = ref.watch(dictationControllerProvider);
    final notifications = ref.watch(notificationsControllerProvider);

    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == DictationPhase.recording ||
          next.phase == DictationPhase.paused) {
        context.go('/recording');
      } else if (next.phase == DictationPhase.processing) {
        context.go('/processing');
      } else if (next.phase == DictationPhase.completed ||
          next.phase == DictationPhase.error) {
        context.go('/result');
      }
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        isDark ? SvaramTheme.darkBackground : SvaramTheme.backgroundNeutral;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final weeklyDays = usage.resolvedWeeklyActivity;
    final maxWeekSec = weeklyDays.fold<int>(0, (m, d) => math.max(m, d.seconds));
    final highlightedDayIdx = _selectedDayIndex ??
        (() {
          if (maxWeekSec > 0) {
            var best = 0;
            for (var i = 1; i < weeklyDays.length; i++) {
              if (weeklyDays[i].seconds >= weeklyDays[best].seconds) best = i;
            }
            return best;
          }
          final todayIdx = weeklyDays.indexWhere((d) => d.isToday);
          return todayIdx >= 0 ? todayIdx : 0;
        })();

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 410,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: SvaramTheme.screenTopGlowDecoration(context, home: true),
              ),
            ),
          ),
          SafeArea(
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
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(17, 10, 17, 112),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        // Top bar: Svaram. + Notification bell with badge + Theme toggle
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipOval(
                                    child: Image.asset(
                                      'assets/images/swaram_logo.png',
                                      width: 28,
                                      height: 28,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Text(
                                    'Swaram.',
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6,
                                      height: 32 / 24,
                                      color: isDark
                                          ? SvaramTheme.darkTextPrimary
                                          : Colors.black,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              InkWell(
                                key: const Key('home_notifications_button'),
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => context.push('/notifications'),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Icon(
                                        Icons.notifications_none_rounded,
                                        size: 22,
                                        color: isDark
                                            ? SvaramTheme.darkTextPrimary
                                            : const Color(0xFF494456),
                                      ),
                                      if (notifications.unreadCount > 0)
                                        Positioned(
                                          right: 0,
                                          top: 0,
                                          child: Container(
                                            width: 8.5,
                                            height: 8.5,
                                            decoration: BoxDecoration(
                                              color: SvaramTheme.badgeRed,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: isDark
                                                    ? SvaramTheme.darkBackground
                                                    : Colors.white,
                                                width: 1.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              InkWell(
                                key: const Key('home_theme_toggle_button'),
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => _toggleTheme(context),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(
                                    isDark
                                        ? Icons.dark_mode_outlined
                                        : Icons.wb_sunny_outlined,
                                    size: 21,
                                    color: isDark
                                        ? SvaramTheme.darkTextPrimary
                                        : Colors.black,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        // Centered Hero Headline
                        Column(
                          children: [
                            Text(
                              'Your voice, everywhere.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.4,
                                height: 34 / 28,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Speak naturally. Get text instantly.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                height: 20 / 14,
                                color: isDark
                                    ? SvaramTheme.darkTextSecondary
                                    : Colors.black,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        // Primary Recording Card with Exact Figma Sky Clouds Image
                        _HeroSkyRecordingCard(
                          isDark: isDark,
                          languageLabel: langPrefs.compactBadge,
                          onLanguageTap: () => context.push('/languages'),
                          onRecordTap: () =>
                              _handleRecordAction(dictation.phase, perms),
                        ),
                        const SizedBox(height: 12),
                        // Weekly Dictation Activity Card
                        _WeeklyActivityCard(
                          isDark: isDark,
                          cardColor: cardColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                          totalMinutes: usage.weeklyTotalMinutes,
                          days: weeklyDays,
                          maxSeconds: maxWeekSec,
                          highlightedIndex: highlightedDayIdx,
                          selectedIndex: _selectedDayIndex,
                          onSelectDay: (idx) {
                            setState(() {
                              _selectedDayIndex =
                                  _selectedDayIndex == idx ? null : idx;
                            });
                          },
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar:
          const SvaramBottomNav(currentTab: SvaramNavTab.home),
    );
  }
}

class _HeroSkyRecordingCard extends StatelessWidget {
  const _HeroSkyRecordingCard({
    required this.isDark,
    required this.languageLabel,
    required this.onLanguageTap,
    required this.onRecordTap,
  });

  final bool isDark;
  final String languageLabel;
  final VoidCallback onLanguageTap;
  final VoidCallback onRecordTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? const Color(0xFF1D3349)
        : SvaramTheme.skyBorder;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: SvaramTheme.textPrimary.withValues(alpha: isDark ? 0.40 : 0.05),
            blurRadius: 30.5,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? const [Color(0xFF0C2B40), Color(0xFF0A2436)]
                        : const [Color(0xFFC2E4FC), Color(0xFFE7F5FF)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Transform.scale(
                scale: 1.045,
                child: Image.asset(
                  isDark
                      ? 'assets/images/home_sky_dark_card.png'
                      : 'assets/images/home_sky_card.png',
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  gaplessPlayback: true,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Language Mode Pill
                  GestureDetector(
                    key: const Key('home_language_pill'),
                    onTap: onLanguageTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0B0D11)
                            : SvaramTheme.primaryBlueLight,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDark
                                ? Icons.translate_rounded
                                : Icons.language_rounded,
                            size: 14,
                            color: isDark
                                ? const Color(0xFFBEC6D3)
                                : SvaramTheme.primaryBlueDeep,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            languageLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              height: 16 / 12,
                              letterSpacing: 0.1,
                              color: isDark
                                  ? const Color(0xFFC7CEDB)
                                  : SvaramTheme.primaryBlueDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Diffused glow + symmetric waveform bars + mic circle button
                  Container(
                    height: 72,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 1.0,
                        colors: isDark
                            ? [
                                Colors.white.withValues(alpha: 0.14),
                                SvaramTheme.primaryBlue.withValues(alpha: 0.08),
                                Colors.transparent,
                              ]
                            : [
                                const Color(0xFFA1E6FF).withValues(alpha: 0.55),
                                const Color(0xFFDFFDFF).withValues(alpha: 0.45),
                                const Color(0xFFDFFFFF).withValues(alpha: 0.0),
                              ],
                        stops: isDark
                            ? const [0.0, 0.5, 0.85]
                            : const [0.0, 0.48, 0.78],
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _WaveformGroup(
                          heights: const [12, 20, 28, 16],
                          opacities: isDark
                              ? const [0.45, 0.72, 0.90, 0.65]
                              : const [0.40, 0.60, 0.80, 0.55],
                          barColor: isDark
                              ? Colors.white
                              : SvaramTheme.primaryBlueWave,
                        ),
                        const SizedBox(width: 16),
                        GestureDetector(
                          key: const Key('home_mic_circle_button'),
                          onTap: onRecordTap,
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: isDark ? 0.25 : 0.4),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: (isDark
                                          ? Colors.black
                                          : const Color(0xFF58C2E8))
                                      .withValues(alpha: isDark ? 0.45 : 0.28),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                'assets/images/swaram_logo.png',
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        _WaveformGroup(
                          heights: const [16, 28, 20, 12],
                          opacities: isDark
                              ? const [0.65, 0.90, 0.72, 0.45]
                              : const [0.55, 0.80, 0.60, 0.40],
                          barColor: isDark
                              ? Colors.white
                              : SvaramTheme.primaryBlueWave,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Tap to dictate anything.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      height: 20 / 14,
                      color: isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: Material(
                      color: isDark
                          ? const Color(0xFF4291CA)
                          : SvaramTheme.textPrimary,
                      borderRadius: BorderRadius.circular(9999),
                      child: InkWell(
                        key: const Key('home_start_recording_button'),
                        borderRadius: BorderRadius.circular(9999),
                        onTap: onRecordTap,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isDark
                                  ? Icons.graphic_eq_rounded
                                  : Icons.mic_none_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Start speaking',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 20 / 14,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
    required this.isDark,
    required this.cardColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.totalMinutes,
    required this.days,
    required this.maxSeconds,
    required this.highlightedIndex,
    required this.selectedIndex,
    required this.onSelectDay,
  });

  final bool isDark;
  final Color cardColor;
  final Color textPrimary;
  final Color textSecondary;
  final int totalMinutes;
  final List<WeeklyActivityDay> days;
  final int maxSeconds;
  final int highlightedIndex;
  final int? selectedIndex;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark ? SvaramTheme.darkBorder : SvaramTheme.skyBorder;
    final inactiveBarColor =
        isDark ? SvaramTheme.darkSurfaceElevated : SvaramTheme.primaryBlueLight;

    final selectedDay =
        selectedIndex != null && selectedIndex! < days.length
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
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: SvaramTheme.textPrimary.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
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
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 112,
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
                        day: days[i],
                        maxSeconds: maxSeconds,
                        isHighlighted: i == highlightedIndex,
                        activeColor: SvaramTheme.primaryBlue,
                        inactiveColor: inactiveBarColor,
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
      barHeight = day.isToday ? 28.0 : 20.0;
    } else if (day.seconds <= 0) {
      barHeight = 18.0;
    } else {
      final ratio = (day.seconds / maxSeconds).clamp(0.15, 1.0);
      barHeight = 24.0 + ratio * 58.0; // max 82px matching Figma
    }

    final useActive =
        isHighlighted && (maxSeconds > 0 || day.isToday);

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
