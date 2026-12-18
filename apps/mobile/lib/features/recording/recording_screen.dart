import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart' show menuBackground;
import '../languages/languages_controller.dart';
import '../usage/usage_controller.dart';
import 'dictation_controller.dart';
import 'processing_overlay.dart';

class RecordingScreen extends ConsumerWidget {
  const RecordingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(dictationControllerProvider.select((s) => s.phase));
    final sessionLang =
        ref.watch(dictationControllerProvider.select((s) => s.sessionLanguage));
    final langPrefs = ref.watch(languagePreferencesProvider);
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();

    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == DictationPhase.completed ||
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

    final label = sessionLang == null
        ? langPrefs.compactBadge
        : formatCompactLanguageBadge(
            recognitionMode: sessionLang.recognitionMode,
            preferredLanguage: sessionLang.preferredLanguage,
            writingStyle: sessionLang.writingStyle,
            perLanguageWritingPreferences:
                sessionLang.perLanguageWritingPreferences,
          );
    final muted =
        isDark ? SvaramTheme.darkSurfaceElevated : const Color(0xffedf3fa);
    final statusColor = isPaused
        ? (isDark ? const Color(0xffffc879) : const Color(0xffa55307))
        : (isDark ? const Color(0xffff8992) : const Color(0xffc22d46));
    void close() {
      ref.read(dictationControllerProvider.notifier).cancelDictation();
      context.go('/home');
    }

    final content = SafeArea(child: LayoutBuilder(builder: (context, viewport) {
      final compact = viewport.maxHeight < 640;
      return SingleChildScrollView(
          child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: viewport.maxHeight),
        child: IntrinsicHeight(
            child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Row(children: [
                IconButton.filledTonal(
                    tooltip: 'Cancel recording',
                    onPressed: close,
                    style: IconButton.styleFrom(
                        backgroundColor: muted, foregroundColor: textPrimary),
                    icon: const Icon(Icons.close_rounded, size: 21)),
                const SizedBox(width: 12),
                Expanded(
                    child: Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                              color: muted,
                              borderRadius: BorderRadius.circular(24)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.translate_rounded,
                                size: 17, color: textSecondary),
                            const SizedBox(width: 8),
                            Flexible(
                                child: Text(label,
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: textPrimary))),
                          ]),
                        ))),
              ])),
          SizedBox(
              height: viewport.maxHeight > 700
                  ? 42
                  : compact
                      ? 4
                      : 14),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(isPaused ? Icons.pause_circle_filled_rounded : Icons.circle,
                size: isPaused ? 16 : 9, color: statusColor),
            const SizedBox(width: 7),
            Text(isPaused ? 'Paused' : 'Recording',
                style: TextStyle(
                    color: statusColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: Text(isPaused ? 'Recording paused' : 'Listening…',
                      key: ValueKey(isPaused),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 34,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.2,
                          color: textPrimary)))),
          if (!compact) const SizedBox(height: 8),
          if (!compact)
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                    isPaused
                        ? 'Resume to keep speaking or stop to transcribe.'
                        : 'Speak naturally. Tap Stop when you’re done.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 14, height: 1.4, color: textSecondary))),
          Expanded(
              child: Center(
                  child: ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: compact ? 84 : 148, maxHeight: 360, maxWidth: 780),
            child: _VoiceReactiveWaveform(
                isDark: isDark, live: phase == DictationPhase.recording),
          ))),
          _IsolatedDurationReadout(
              textPrimary: textPrimary, textSecondary: textSecondary),
          const SizedBox(height: 6),
          Text('${usage.remainingMinutes} minutes remaining this month',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: textSecondary)),
          SizedBox(
              height: viewport.maxHeight > 700
                  ? 44
                  : compact
                      ? 10
                      : 20),
          ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Row(children: [
                Expanded(
                    child: _Control(
                        label: 'Cancel',
                        tooltip: 'Cancel (no charge)',
                        icon: Icons.delete_outline_rounded,
                        background: muted,
                        foreground: textPrimary,
                        onPressed: () => ref
                            .read(dictationControllerProvider.notifier)
                            .cancelDictation())),
                Expanded(
                    child: _Control(
                        label: 'Stop',
                        tooltip: 'Stop and transcribe',
                        icon: Icons.stop_rounded,
                        primary: true,
                        background: const Color(0xffe63550),
                        foreground: Colors.white,
                        onPressed: () => ref
                            .read(dictationControllerProvider.notifier)
                            .stopDictation())),
                Expanded(
                    child: _Control(
                        label: isPaused ? 'Resume' : 'Pause',
                        icon: isPaused
                            ? Icons.play_arrow_rounded
                            : Icons.pause_rounded,
                        background: muted,
                        foreground: textPrimary,
                        onPressed: () {
                          final notifier =
                              ref.read(dictationControllerProvider.notifier);
                          if (isPaused) {
                            notifier.resumeDictation();
                          } else {
                            notifier.pauseDictation();
                          }
                        })),
              ])),
          Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: 16, vertical: compact ? 8 : 20),
              child: Text('Canceling won’t use your minutes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: textSecondary))),
        ])),
      ));
    }));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && phase != DictationPhase.processing) close();
      },
      child: ProcessingOverlay(
        active: phase == DictationPhase.processing,
        child: Scaffold(
          backgroundColor: menuBackground,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 410,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: SvaramTheme.screenTopGlowDecoration(context),
                  ),
                ),
              ),
              content,
            ],
          ),
        ),
      ),
    );
  }
}

class _Control extends StatelessWidget {
  const _Control(
      {required this.label,
      required this.icon,
      required this.background,
      required this.foreground,
      required this.onPressed,
      this.primary = false,
      this.tooltip});
  final String label;
  final String? tooltip;
  final IconData icon;
  final Color background, foreground;
  final VoidCallback onPressed;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    return Semantics(
        button: true,
        label: tooltip ?? label,
        onTap: onPressed,
        excludeSemantics: true,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              height: 86,
              child: Center(
                  child: Container(
                padding: EdgeInsets.all(primary ? 6 : 0),
                decoration: primary
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: background.withValues(alpha: .32),
                            width: 1.5),
                        boxShadow: [
                            BoxShadow(
                                color: background.withValues(alpha: .16),
                                blurRadius: 24,
                                offset: const Offset(0, 6))
                          ])
                    : null,
                child: IconButton.filled(
                    tooltip: tooltip ?? label,
                    style: IconButton.styleFrom(
                        backgroundColor: background,
                        foregroundColor: foreground,
                        fixedSize: Size.square(primary ? 70 : 54)),
                    onPressed: onPressed,
                    iconSize: primary ? 38 : 25,
                    icon: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: Icon(icon, key: ValueKey(icon)))),
              ))),
          const SizedBox(height: 6),
          GestureDetector(
              onTap: onPressed,
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          primary ? FontWeight.w700 : FontWeight.w500))),
        ]));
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
            fontSize: 48,
            letterSpacing: -1.6,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Limit ${_formatDuration(maxSec * 1000)}',
          style: TextStyle(fontSize: 13, color: textSecondary),
        ),
      ],
    );
  }
}

class _VoiceReactiveWaveform extends ConsumerStatefulWidget {
  const _VoiceReactiveWaveform({required this.isDark, required this.live});
  final bool isDark, live;
  @override
  ConsumerState<_VoiceReactiveWaveform> createState() =>
      _VoiceReactiveWaveformState();
}

class _VoiceReactiveWaveformState extends ConsumerState<_VoiceReactiveWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController phase = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));
  bool reduced = false;
  void syncMotion() {
    if (widget.live && !reduced) {
      if (!phase.isAnimating) phase.repeat();
    } else {
      phase.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    syncMotion();
  }

  @override
  void didUpdateWidget(_VoiceReactiveWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.live != oldWidget.live) syncMotion();
  }

  @override
  void dispose() {
    phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final input =
        ref.watch(dictationControllerProvider.select((s) => s.amplitude));
    // Remove the recorder's silence floor, then lift quiet syllables.
    final loudness = math.sqrt(((input - .05) / .95).clamp(0.0, 1.0));
    return RepaintBoundary(
        child: TweenAnimationBuilder<double>(
      tween: Tween(end: widget.live ? .12 + .88 * loudness : 0.0),
      duration: reduced
          ? Duration.zero
          : Duration(milliseconds: widget.live ? 145 : 310),
      curve: Curves.easeOutCubic,
      builder: (_, energy, child) => CustomPaint(
        size: Size.infinite,
        painter: _WavePainter(phase, energy, widget.isDark),
      ),
    ));
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.phase, this.energy, this.dark) : super(repaint: phase);
  final Animation<double> phase;
  final double energy;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final mid = size.height / 2;
    final time = phase.value * 2 * math.pi;
    final height = math.min(mid * .95, size.width * .35) * energy;
    final colors = dark
        ? const [
            Color(0xff42eed6),
            Color(0xff53c5ff),
            Color(0xff969bff),
            Color(0xffef92ff)
          ]
        : const [
            Color(0xff06b8bc),
            Color(0xff168bff),
            Color(0xff6456ee),
            Color(0xffce65db)
          ];
    final shader = LinearGradient(colors: colors).createShader(bounds);
    final glow = colors[1].withValues(alpha: (dark ? .18 : .10) * energy);
    canvas.drawOval(
        bounds,
        Paint()
          ..shader = RadialGradient(colors: [glow, glow.withValues(alpha: 0)])
              .createShader(bounds));
    final axis = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .18);
    for (double x = 4; x < size.width; x += 8) {
      canvas.drawCircle(Offset(x, mid), 1, axis);
    }
    if (energy <= .001) return;

    // Each ribbon has two moving edges. A squared sine keeps both ends
    // tangent to the baseline. All frequencies loop at the same phase.
    final steps = (size.width / 3).ceil().clamp(60, 220);
    for (var layer = 0; layer < 3; layer++) {
      final top = <Offset>[], bottom = <Offset>[];
      final shift = layer * 2.1;
      final direction = layer == 1 ? -1 : 1;
      for (var i = 0; i <= steps; i++) {
        final x = i / steps;
        final envelope = math.sin(math.pi * x);
        final gain = height * envelope * envelope * (.76 + .12 * layer);
        final angle =
            x * math.pi * (4.6 + layer * .7) - direction * time * 2 + shift;
        final y = .68 * math.sin(angle) +
            .23 * math.sin(x * math.pi * 10 + time * 3 + shift);
        final twist = .52 * math.sin(angle + time + shift);
        top.add(Offset(size.width * x, mid + gain * y));
        bottom.add(Offset(size.width * x, mid + gain * twist));
      }
      final band = Path()..addPolygon([...top, ...bottom.reversed], true);
      final edge = Path()..addPolygon(top, false);
      final paint = Paint()..shader = shader;
      canvas.drawPath(band,
          paint..color = Colors.white.withValues(alpha: dark ? .22 : .16));
      paint
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
          edge,
          paint
            ..strokeWidth = 7
            ..color = const Color(0x12569bff));
      canvas.drawPath(
          edge,
          paint
            ..strokeWidth = 1.3 + .6 * layer
            ..color = Colors.white.withValues(alpha: .56 + .2 * layer));
      canvas.drawPath(
          Path()..addPolygon(bottom, false),
          paint
            ..strokeWidth = 1
            ..color = const Color(0x994987ff));
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.phase != phase || old.energy != energy || old.dark != dark;
}
