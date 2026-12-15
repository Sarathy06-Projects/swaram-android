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
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final priceLabel = billing.products.isNotEmpty
        ? '${billing.products.first.price}/mo'
        : '\$19.99/mo';
    final isPro = usage.planName == 'Pro';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Say more, type less.',
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.15,
              letterSpacing: -0.6,
              color: textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Unlock more voice typing with Svaram Pro.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: textSecondary),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: SvaramTheme.primaryPurple, width: 1.6),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: SvaramTheme.primaryPurple.withValues(alpha: 0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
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
                    'Svaram Pro',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  Text(
                    priceLabel,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: SvaramTheme.primaryPurple,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'For daily voice productivity',
                style: TextStyle(fontSize: 13, color: textSecondary),
              ),
              const SizedBox(height: 16),
              const _PlanBullet(text: '180 minutes monthly allowance'),
              const _PlanBullet(text: 'Full multilingual transcription'),
              const _PlanBullet(text: 'Advanced preferences & saved snippets'),
              const _PlanBullet(text: 'Full transcription history'),
              const _PlanBullet(text: 'Priority support'),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: billing.isLoading || isPro
                    ? null
                    : () =>
                        ref.read(billingControllerProvider.notifier).purchasePro(),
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
                    : Text(isPro ? 'Current plan' : 'Upgrade to Pro'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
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
                  Text(
                    'Free',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: borderColor.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      usage.planName == 'Free' ? 'Current plan' : '15 min/mo',
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const _PlanBullet(text: '15 minutes per month'),
              const _PlanBullet(text: 'Multilingual transcription'),
              const _PlanBullet(text: 'Floating assistant & Svaram keyboard'),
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
          'Renews monthly at $priceLabel via Google Play. Cancel anytime in Play Store settings.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: textSecondary),
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: billing.isLoading
                ? null
                : () => ref
                    .read(billingControllerProvider.notifier)
                    .restorePurchases(),
            child: const Text('Restore purchases'),
          ),
        ),
      ],
    );
  }
}

class _PlanBullet extends StatelessWidget {
  const _PlanBullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            size: 16,
            color: SvaramTheme.primaryPurple,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
