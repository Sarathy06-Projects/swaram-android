import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/svaram_theme.dart';
import '../usage/usage_controller.dart';
import 'billing_controller.dart';

/// Shared subscription plans showcase and Google Play Billing action section,
/// rendered inside both [UsageScreen] and [SubscriptionScreen].
class SubscriptionPlansSection extends ConsumerWidget {
  const SubscriptionPlansSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billing = ref.watch(billingControllerProvider);
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderLightCool;
    final mutedPillColor =
        isDark ? SvaramTheme.darkSurfaceElevated : const Color(0xFFF1F4F8);
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final priceAmount =
        billing.products.isNotEmpty ? billing.products.first.price : '\$19.99';
    final isPro = usage.planName == 'Pro';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Say more. Type less.',
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w600,
              height: 34 / 28,
              letterSpacing: -0.4,
              color: textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Unlock more voice typing with Swaram Pro.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: textSecondary),
        ),
        const SizedBox(height: 18),
        // PRO plan card (matched to Figma Dark/Light Blue sample)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: SvaramTheme.primaryBlue, width: 2),
            boxShadow: [
              BoxShadow(
                color: SvaramTheme.primaryBlue.withValues(alpha: isDark ? 0.14 : 0.10),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: SvaramTheme.primaryBlueLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: SvaramTheme.primaryBlue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PRO',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'For daily voice productivity',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        priceAmount,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '/month',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _PlanBullet(
                text: '180 Minutes/month',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: '50+ language support',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: 'Full multilingual transcription',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: 'No restriction for continuous recording',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: 'Full transcription history',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: 'Priority support',
                isProHighlight: true,
              ),
              const _PlanBullet(
                text: 'No ads',
                isProHighlight: true,
                bottomMargin: 0,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SvaramTheme.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(9999),
                    ),
                  ),
                  onPressed: billing.isLoading || isPro
                      ? null
                      : () => ref
                          .read(billingControllerProvider.notifier)
                          .purchasePro(),
                  child: billing.isLoading
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text('Connecting to Play Store...'),
                          ],
                        )
                      : Text(
                          isPro ? 'Current plan' : 'Upgrade to Pro',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // FREE plan card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: SvaramTheme.textPrimary.withValues(alpha: 0.03),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'FREE',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: textPrimary,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: mutedPillColor,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      usage.planName == 'Free' ? 'Current plan' : '15 min/mo',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _PlanBullet(
                text: '15 minutes/month',
                textColor: textSecondary,
              ),
              _PlanBullet(
                text: 'Limited languages',
                textColor: textSecondary,
              ),
              _PlanBullet(
                text: 'Basic history',
                textColor: textSecondary,
                bottomMargin: 0,
              ),
            ],
          ),
        ),
        if (billing.statusMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            billing.statusMessage!,
            textAlign: TextAlign.center,
            style:
                const TextStyle(color: SvaramTheme.successGreen, fontSize: 13),
          ),
        ],
        if (billing.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            billing.errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: SvaramTheme.dangerRed, fontSize: 13),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'Renews monthly at $priceAmount via Google Play. Cancel anytime in Play Store settings.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: billing.isLoading
                ? null
                : () => ref
                    .read(billingControllerProvider.notifier)
                    .restorePurchases(),
            child: const Text(
              'Restore purchases',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: SvaramTheme.primaryBlueLink,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlanBullet extends StatelessWidget {
  const _PlanBullet({
    required this.text,
    this.isProHighlight = false,
    this.textColor,
    this.bottomMargin = 7,
  });

  final String text;
  final bool isProHighlight;
  final Color? textColor;
  final double bottomMargin;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultColor =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final mutedColor =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomMargin),
      child: Row(
        children: [
          Icon(
            isProHighlight
                ? Icons.check_circle_outline_rounded
                : Icons.check_rounded,
            size: isProHighlight ? 18 : 16,
            color: isProHighlight ? SvaramTheme.primaryBlue : mutedColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: textColor ?? defaultColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
