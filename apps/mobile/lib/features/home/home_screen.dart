import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/providers.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../authentication/auth_controller.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../recording/dictation_controller.dart';
import '../snippets/snippets_controller.dart';
import '../usage/usage_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(permissionControllerProvider.notifier).refresh();
      await ref.read(languagePreferencesProvider.notifier).loadFromServer();
      ref.read(snippetsControllerProvider);
    });
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _handleRecordAction(
    DictationPhase phase,
    PermissionSnapshot perms,
  ) async {
    if (phase == DictationPhase.recording || phase == DictationPhase.paused) {
      context.go('/recording');
      return;
    }

    if (!perms.microphone) {
      if (perms.microphoneStatus == MicrophonePermissionStatus.permanentlyDenied) {
        if (mounted) context.push('/permissions');
        return;
      }
      await ref.read(permissionControllerProvider.notifier).requestMicrophone();
      if (!mounted) return;
      final latest = ref.read(permissionControllerProvider).snapshot;
      if (!latest.microphone) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Microphone permission is required to start recording.'),
          ),
        );
        return;
      }
    }

    await ref.read(dictationControllerProvider.notifier).startDictation();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final permState = ref.watch(permissionControllerProvider);
    final perms = permState.snapshot;
    final usageAsync = ref.watch(usageSummaryProvider);
    final historyAsync = ref.watch(transcriptHistoryProvider);
    final langPrefs = ref.watch(languagePreferencesProvider);
    final dictation = ref.watch(dictationControllerProvider);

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
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final userName = auth.session?.displayName ?? 'Svaram User';
    final usage = usageAsync.valueOrNull ?? const UsageSummaryModel.freeDefaults();
    final history = historyAsync.valueOrNull ?? const <TranscriptItem>[];

    final totalWords = history.fold<int>(
      0,
      (sum, item) =>
          sum + item.transcriptText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
    );
    final totalSeconds = history.fold<int>(0, (sum, item) => sum + item.audioDurationSeconds);
    final timeSavedMinutes = (totalWords / 35.0).round();
    final avgConfidence = history.where((h) => h.confidence != null).isEmpty
        ? null
        : history
                .where((h) => h.confidence != null)
                .map((h) => h.confidence!)
                .reduce((a, b) => a + b) /
            history.where((h) => h.confidence != null).length;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(usageSummaryProvider);
          ref.invalidate(transcriptHistoryProvider);
          await ref.read(permissionControllerProvider.notifier).refresh();
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? const [Color(0xFF1E1A33), SvaramTheme.darkBackground]
                        : const [Color(0xFFF3EEFF), Color(0xFFFDF5EE), SvaramTheme.backgroundNeutral],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _greeting(),
                                    style: TextStyle(fontSize: 12, color: textSecondary),
                                  ),
                                  Text(
                                    userName,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                final current = ref.read(themeModeProvider);
                                ref.read(themeModeProvider.notifier).state =
                                    (current == ThemeMode.dark ||
                                            (current == ThemeMode.system && isDark))
                                        ? ThemeMode.light
                                        : ThemeMode.dark;
                              },
                              icon: Icon(
                                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                                color: textPrimary,
                              ),
                              tooltip: 'Toggle theme',
                            ),
                            GestureDetector(
                              onTap: () => context.push('/subscription'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${usage.planName} plan',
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
                        const SizedBox(height: 22),
                        Text(
                          'Your voice, everywhere.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.7,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Speak naturally. Get text instantly.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: textSecondary),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: borderColor),
                            boxShadow: isDark
                                ? null
                                : [
                                    BoxShadow(
                                      color: SvaramTheme.primaryPurple.withValues(alpha: 0.08),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                          ),
                          child: Column(
                            children: [
                              GestureDetector(
                                onTap: () => context.push('/languages'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: SvaramTheme.primaryPurple.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    langPrefs.compactBadge,
                                    style: const TextStyle(
                                      color: SvaramTheme.primaryPurple,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Container(
                                width: 84,
                                height: 84,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      SvaramTheme.primaryPurple.withValues(alpha: 0.2),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: dictation.phase == DictationPhase.processing
                                        ? null
                                        : () => _handleRecordAction(
                                              dictation.phase,
                                              perms,
                                            ),
                                    child: const CircleAvatar(
                                      radius: 28,
                                      backgroundColor: SvaramTheme.primaryPurple,
                                      child: Icon(
                                        Icons.mic_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                dictation.phase == DictationPhase.recording ||
                                        dictation.phase == DictationPhase.paused
                                    ? 'Recording in progress.'
                                    : 'Tap to dictate anything.',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                onPressed: dictation.phase == DictationPhase.processing
                                    ? null
                                    : () => _handleRecordAction(
                                          dictation.phase,
                                          perms,
                                        ),
                                child: Text(
                                  dictation.phase == DictationPhase.recording ||
                                          dictation.phase == DictationPhase.paused
                                      ? 'Open active recording'
                                      : (dictation.phase == DictationPhase.processing
                                          ? 'Transcribing...'
                                          : 'Start recording'),
                                ),
                              ),
                              if (!perms.isReadyForDictation) ...[
                                const SizedBox(height: 10),
                                TextButton.icon(
                                  onPressed: () => context.push('/permissions'),
                                  icon: const Icon(Icons.tune_rounded, size: 16),
                                  label: const Text('Complete device permissions setup'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (usageAsync.isLoading && !usageAsync.hasValue) ...[
                    const SvaramSyncBanner(
                      message: 'Syncing your monthly quota and recent stats...',
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.schedule_rounded,
                          iconColor: SvaramTheme.primaryPurple,
                          value: '${timeSavedMinutes}m',
                          label: 'Time saved',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.notes_rounded,
                          iconColor: SvaramTheme.warningOrange,
                          value: '$totalWords',
                          label: 'Words dictated',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.bolt_rounded,
                          iconColor: SvaramTheme.infoBlue,
                          value: '${usage.remainingMinutes} min',
                          label: 'of ${usage.monthlyAllowanceMinutes} min quota',
                          progress: 1.0 - usage.progressRatio,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MetricCard(
                          icon: Icons.verified_outlined,
                          iconColor: SvaramTheme.successGreen,
                          value: avgConfidence != null
                              ? '${(avgConfidence * 100).toStringAsFixed(1)}%'
                              : '--',
                          label: 'Voice accuracy',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _WeeklyActivityCard(
                    totalMinutes: (totalSeconds / 60).ceil(),
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 16),
                  _FloatingAssistantQuickCard(
                    overlayGranted: perms.overlay,
                    onShowBubble: () => ref
                        .read(permissionControllerProvider.notifier)
                        .showOverlayBubble(),
                    onOpenSetup: () => context.push('/permissions'),
                    onOpenSnippets: () => context.go('/notes'),
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const SvaramBottomNav(currentTab: SvaramNavTab.home),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    this.progress,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 17),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: iconColor.withValues(alpha: 0.15),
                color: iconColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeeklyActivityCard extends StatelessWidget {
  const _WeeklyActivityCard({
    required this.totalMinutes,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
  });

  final int totalMinutes;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final todayIndex = DateTime.now().weekday - 1;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Weekly activity',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                  Text(
                    'Minutes dictated per day',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ],
              ),
              Text(
                '$totalMinutes min total',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: SvaramTheme.primaryPurple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final isToday = i == todayIndex;
                final barHeight = isToday && totalMinutes > 0
                    ? (20.0 + (totalMinutes.clamp(1, 30) * 1.3))
                    : 10.0;
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        width: 12,
                        height: barHeight,
                        decoration: BoxDecoration(
                          color: isToday
                              ? SvaramTheme.primaryPurple
                              : SvaramTheme.primaryPurple.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        days[i],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                          color: isToday ? textPrimary : textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingAssistantQuickCard extends StatelessWidget {
  const _FloatingAssistantQuickCard({
    required this.overlayGranted,
    required this.onShowBubble,
    required this.onOpenSetup,
    required this.onOpenSnippets,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
  });

  final bool overlayGranted;
  final VoidCallback onShowBubble;
  final VoidCallback onOpenSetup;
  final VoidCallback onOpenSnippets;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Floating assistant',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Show the floating bubble over WhatsApp, Gmail, or browsers, and access pinned snippets.',
            style: TextStyle(fontSize: 12, color: textSecondary),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: overlayGranted ? onShowBubble : onOpenSetup,
                  icon: const Icon(Icons.bubble_chart_rounded, size: 18),
                  label: Text(overlayGranted ? 'Show bubble' : 'Enable overlay'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onOpenSnippets,
                  icon: const Icon(Icons.push_pin_outlined, size: 18),
                  label: const Text('Snippets'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
