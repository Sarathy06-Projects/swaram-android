import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../recording/dictation_controller.dart';

class ProcessingScreen extends ConsumerWidget {
  const ProcessingScreen({super.key});

  String _headlineForStep(DictationProcessingStep step) {
    return switch (step) {
      DictationProcessingStep.preparingAudio => 'Finalizing your audio.',
      DictationProcessingStep.authorizing => 'Checking quota & token.',
      DictationProcessingStep.transcribing => 'Recognizing speech.',
      DictationProcessingStep.formatting => 'Formatting & inserting text.',
    };
  }

  List<SvaramLoaderStep> _buildSteps(
    DictationProcessingStep currentStep,
    String languageLabel,
    int durationSeconds,
  ) {
    final activeIdx = currentStep.index;

    SvaramStepStatus statusFor(int index) {
      if (index < activeIdx) return SvaramStepStatus.completed;
      if (index == activeIdx) return SvaramStepStatus.active;
      return SvaramStepStatus.pending;
    }

    final durationText = durationSeconds > 0 ? '${durationSeconds}s WAV' : 'WAV ready';

    return [
      SvaramLoaderStep(
        title: 'Preparing voice audio',
        subtitle: activeIdx > 0
            ? 'Noise-filtered $durationText captured cleanly'
            : 'Applying noise suppression & finalizing WAV frames...',
        status: statusFor(0),
      ),
      SvaramLoaderStep(
        title: 'Authorizing Nova-3 session',
        subtitle: activeIdx > 1
            ? 'Quota verified & short-lived token ready'
            : (activeIdx == 1
                ? 'Checking remaining minutes & obtaining Deepgram token...'
                : 'Verifies remaining monthly allowance'),
        status: statusFor(1),
      ),
      SvaramLoaderStep(
        title: 'Transcribing voice ($languageLabel)',
        subtitle: activeIdx > 2
            ? 'Speech decoded with Deepgram Nova-3'
            : (activeIdx == 2
                ? 'Streaming $durationText to Deepgram Nova-3...'
                : 'Uses Nova-3 multilingual & custom vocabulary'),
        status: statusFor(2),
      ),
      SvaramLoaderStep(
        title: 'Formatting & saving',
        subtitle: activeIdx == 3
            ? 'Applying script style, numerals & saving transcript...'
            : 'Formats script style & records usage',
        status: statusFor(3),
      ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dictation = ref.watch(dictationControllerProvider);

    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == DictationPhase.completed ||
          next.phase == DictationPhase.error) {
        context.go('/result');
      } else if (next.phase == DictationPhase.idle) {
        context.go('/home');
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

    final step = dictation.processingStep;
    final stepNumber = step.index + 1;
    final durationSec = ((dictation.durationMs + 999) ~/ 1000).clamp(0, 300);
    final sessionLang = dictation.sessionLanguage;
    final languageLabel = sessionLang == null
        ? 'Automatic'
        : formatCompactLanguageBadge(
            recognitionMode: sessionLang.recognitionMode,
            preferredLanguage: sessionLang.preferredLanguage,
            writingStyle: sessionLang.writingStyle,
            perLanguageWritingPreferences:
                sessionLang.perLanguageWritingPreferences,
          );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 0.9,
            colors: isDark
                ? const [Color(0xFF231E3A), SvaramTheme.darkBackground]
                : const [Color(0xFFFCEFE8), SvaramTheme.backgroundNeutral],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: borderColor),
                        boxShadow: [
                          BoxShadow(
                            color:
                                SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: SvaramTheme.primaryPurple,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: SvaramTheme.primaryPurple.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        'Step $stepNumber of 4 · $languageLabel',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: SvaramTheme.primaryPurple,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _headlineForStep(step),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        height: 1.18,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Powered by Deepgram Nova-3 Multilingual',
                      style: TextStyle(fontSize: 13.5, color: textSecondary),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: stepNumber / 4,
                        minHeight: 5,
                        backgroundColor:
                            SvaramTheme.primaryPurple.withValues(alpha: 0.14),
                        color: SvaramTheme.primaryPurple,
                      ),
                    ),
                    const SizedBox(height: 22),
                    SvaramStepLoaderCard(
                      key: const Key('transcript_stepper_loader'),
                      steps: _buildSteps(step, languageLabel, durationSec),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
