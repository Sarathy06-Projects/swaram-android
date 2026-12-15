import 'package:flutter/material.dart';
import '../../core/theme/svaram_theme.dart';

enum SvaramStepStatus {
  completed,
  active,
  pending,
  failed,
}

class SvaramLoaderStep {
  const SvaramLoaderStep({
    required this.title,
    required this.subtitle,
    required this.status,
  });

  final String title;
  final String subtitle;
  final SvaramStepStatus status;
}

/// Vertical connected stepper card used by Transcript Processing and Sign-In
/// to communicate real-time progress at every asynchronous stage.
class SvaramStepLoaderCard extends StatelessWidget {
  const SvaramStepLoaderCard({
    super.key,
    required this.steps,
  });

  final List<SvaramLoaderStep> steps;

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
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            _StepperRow(
              step: steps[i],
              isLast: i == steps.length - 1,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              lineColor: borderColor,
            ),
        ],
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.step,
    required this.isLast,
    required this.textPrimary,
    required this.textSecondary,
    required this.lineColor,
  });

  final SvaramLoaderStep step;
  final bool isLast;
  final Color textPrimary;
  final Color textSecondary;
  final Color lineColor;

  @override
  Widget build(BuildContext context) {
    final Color accentColor;
    final String statusLabel;

    switch (step.status) {
      case SvaramStepStatus.completed:
        accentColor = SvaramTheme.successGreen;
        statusLabel = 'Done';
      case SvaramStepStatus.active:
        accentColor = SvaramTheme.primaryPurple;
        statusLabel = 'In progress';
      case SvaramStepStatus.failed:
        accentColor = SvaramTheme.dangerRed;
        statusLabel = 'Failed';
      case SvaramStepStatus.pending:
        accentColor = textSecondary;
        statusLabel = 'Waiting';
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                _StepIndicator(status: step.status, borderColor: lineColor),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: step.status == SvaramStepStatus.completed
                            ? SvaramTheme.successGreen.withValues(alpha: 0.45)
                            : lineColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          step.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: step.status == SvaramStepStatus.active
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: step.status == SvaramStepStatus.pending
                                ? textSecondary
                                : textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    step.subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({
    required this.status,
    required this.borderColor,
  });

  final SvaramStepStatus status;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      SvaramStepStatus.completed => Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: SvaramTheme.successGreen,
          ),
          child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
        ),
      SvaramStepStatus.failed => Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: SvaramTheme.dangerRed,
          ),
          child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
        ),
      SvaramStepStatus.active => Container(
          width: 24,
          height: 24,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: SvaramTheme.primaryPurple.withValues(alpha: 0.14),
            border: Border.all(color: SvaramTheme.primaryPurple, width: 1.5),
          ),
          child: const CircularProgressIndicator(
            strokeWidth: 2,
            color: SvaramTheme.primaryPurple,
          ),
        ),
      SvaramStepStatus.pending => Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.transparent,
            border: Border.all(color: borderColor, width: 1.6),
          ),
          child: Center(
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: borderColor,
              ),
            ),
          ),
        ),
    };
  }
}

/// Meaningful compact status banner + progress indicator shown during
/// background API sync or initial screen hydration.
class SvaramSyncBanner extends StatelessWidget {
  const SvaramSyncBanner({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: SvaramTheme.primaryPurple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: SvaramTheme.primaryPurple.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: SvaramTheme.primaryPurple,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: SvaramTheme.primaryPurple,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean placeholder skeleton card used while list content is fetching.
class SvaramSkeletonList extends StatelessWidget {
  const SvaramSkeletonList({
    super.key,
    required this.loadingLabel,
    this.itemCount = 3,
  });

  final String loadingLabel;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final shimmerTone = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : SvaramTheme.textPrimary.withValues(alpha: 0.07);

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: itemCount + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == 0) {
          return SvaramSyncBanner(message: loadingLabel);
        }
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
                height: 14,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: shimmerTone,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 14,
                width: 210,
                decoration: BoxDecoration(
                  color: shimmerTone,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    height: 22,
                    width: 72,
                    decoration: BoxDecoration(
                      color: shimmerTone,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 22,
                    width: 54,
                    decoration: BoxDecoration(
                      color: shimmerTone,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
