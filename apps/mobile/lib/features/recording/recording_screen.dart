import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../languages/languages_controller.dart';
import '../usage/usage_controller.dart';
import 'dictation_controller.dart';

class RecordingScreen extends ConsumerWidget {
  const RecordingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(dictationControllerProvider.select((s) => s.phase));
    final sessionLang =
        ref.watch(dictationControllerProvider.select((s) => s.sessionLanguage));
    final langPrefs = ref.watch(languagePreferencesProvider);
    final usage =
        ref.watch(usageSummaryProvider).valueOrNull ?? const UsageSummaryModel.freeDefaults();

    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == DictationPhase.processing) {
        context.go('/processing');
      } else if (next.phase == DictationPhase.completed ||
          next.phase == DictationPhase.error) {
        context.go('/result');
      } else if (next.phase == DictationPhase.idle) {
        context.go('/home');
      }
    });

    final isPaused = phase == DictationPhase.paused;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(dictationControllerProvider.notifier).cancelDictation();
          context.go('/home');
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      tooltip: 'Cancel recording',
                      onPressed: () {
                        ref.read(dictationControllerProvider.notifier).cancelDictation();
                        context.go('/home');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: (isPaused ? SvaramTheme.warningOrange : SvaramTheme.dangerRed)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 4,
                            backgroundColor:
                                isPaused ? SvaramTheme.warningOrange : SvaramTheme.dangerRed,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isPaused ? 'Paused' : 'Recording',
                            style: TextStyle(
                              color: isPaused ? SvaramTheme.warningOrange : SvaramTheme.dangerRed,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        sessionLang != null
                            ? formatCompactLanguageBadge(
                                recognitionMode: sessionLang.recognitionMode,
                                preferredLanguage: sessionLang.preferredLanguage,
                                writingStyle: sessionLang.writingStyle,
                                perLanguageWritingPreferences:
                                    sessionLang.perLanguageWritingPreferences,
                              )
                            : langPrefs.compactBadge,
                        style: const TextStyle(
                          color: SvaramTheme.primaryPurple,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  isPaused ? 'Recording paused' : 'Listening to you...',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isPaused
                      ? 'Tap Resume to keep speaking, or Stop to transcribe.'
                      : 'Speak naturally. Svaram will handle the rest.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: textSecondary),
                ),
                const Spacer(),
                _VoiceReactiveWaveform(isDark: isDark, isPaused: isPaused),
                const SizedBox(height: 22),
                _IsolatedDurationReadout(
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                ),
                const SizedBox(height: 6),
                Text(
                  '${usage.remainingMinutes} minutes remaining this month',
                  style: TextStyle(fontSize: 13, color: textSecondary),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          onPressed: () => ref
                              .read(dictationControllerProvider.notifier)
                              .cancelDictation(),
                          icon: const Icon(Icons.delete_outline_rounded),
                          tooltip: 'Cancel (no charge)',
                        ),
                        const SizedBox(height: 4),
                        Text('Cancel', style: TextStyle(fontSize: 12, color: textSecondary)),
                      ],
                    ),
                    GestureDetector(
                      onTap: () =>
                          ref.read(dictationControllerProvider.notifier).stopDictation(),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: SvaramTheme.primaryPurple,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: SvaramTheme.primaryPurple.withValues(alpha: 0.35),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.stop_rounded, color: Colors.white, size: 34),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Stop',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          onPressed: () {
                            final notifier = ref.read(dictationControllerProvider.notifier);
                            if (isPaused) {
                              notifier.resumeDictation();
                            } else {
                              notifier.pauseDictation();
                            }
                          },
                          icon: Icon(isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                          tooltip: isPaused ? 'Resume' : 'Pause',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isPaused ? 'Resume' : 'Pause',
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Tap Stop to transcribe · Canceling never deducts quota',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceReactiveWaveform extends ConsumerWidget {
  const _VoiceReactiveWaveform({
    required this.isDark,
    required this.isPaused,
  });

  final bool isDark;
  final bool isPaused;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waveform = ref.watch(dictationControllerProvider.select((s) => s.waveform));
    final barColor = isPaused
        ? SvaramTheme.warningOrange.withValues(alpha: 0.7)
        : (isDark ? Colors.white : SvaramTheme.primaryPurple);

    return RepaintBoundary(
      child: Container(
        width: 260,
        height: 140,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              SvaramTheme.primaryPurple.withValues(alpha: 0.22),
              const Color(0xFFFFD8C4).withValues(alpha: isDark ? 0.08 : 0.3),
              Colors.transparent,
            ],
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: CustomPaint(
          painter: _WaveformBarsPainter(
            bars: isPaused ? List.filled(kWaveformBarCount, 0.14) : waveform,
            color: barColor,
          ),
        ),
      ),
    );
  }
}

class _WaveformBarsPainter extends CustomPainter {
  const _WaveformBarsPainter({
    required this.bars,
    required this.color,
  });

  final List<double> bars;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.fill;

    final count = bars.length;
    final spacing = size.width / count;
    final barWidth = (spacing * 0.52).clamp(3.0, 6.0);
    final midY = size.height / 2;

    for (var i = 0; i < count; i++) {
      final level = bars[i].clamp(0.08, 1.0);
      final barHeight = (12.0 + level * (size.height * 0.65)).clamp(12.0, size.height);
      final left = i * spacing + (spacing - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, midY - barHeight / 2, barWidth, barHeight),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformBarsPainter oldDelegate) {
    return oldDelegate.bars != bars || oldDelegate.color != color;
  }
}

class _IsolatedDurationReadout extends ConsumerWidget {
  const _IsolatedDurationReadout({
    required this.textPrimary,
    required this.textSecondary,
  });

  final Color textPrimary;
  final Color textSecondary;

  String _formatDuration(int ms) {
    final totalSeconds = (ms / 1000).floor();
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final durationMs =
        ref.watch(dictationControllerProvider.select((s) => s.durationMs));
    final maxSec = ref
        .watch(dictationControllerProvider.select((s) => s.maxDurationSeconds));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _formatDuration(durationMs),
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Max ${maxSec ~/ 60} min per dictation',
          style: TextStyle(fontSize: 11, color: textSecondary),
        ),
      ],
    );
  }
}
