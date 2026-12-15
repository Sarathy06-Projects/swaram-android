import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/svaram_theme.dart';
import '../usage/usage_controller.dart';
import 'subscription_plans_section.dart';

class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        isDark ? SvaramTheme.darkBackground : SvaramTheme.backgroundNeutral;
    final closeBg = isDark ? SvaramTheme.darkSurface : Colors.white;
    final closeBorder =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderLightCool;
    final iconColor =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final labelColor =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 220,
            child: IgnorePointer(
              child: Container(
                decoration: SvaramTheme.screenTopGlowDecoration(context),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Material(
                        color: closeBg,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).maybePop(),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: closeBorder),
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: iconColor,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        'Current plan: ${usage.planName}',
                        style: TextStyle(
                          color: labelColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    children: const [
                      SubscriptionPlansSection(),
                    ],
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
