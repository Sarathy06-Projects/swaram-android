import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../shared/widgets/menu_style.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../subscription/subscription_plans_section.dart';
import 'usage_controller.dart';

class UsageScreen extends ConsumerWidget {
  const UsageScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(usageSummaryProvider);
    final usage = summary.valueOrNull;
    return MenuScaffold(
        tab: SvaramNavTab.usage,
        action: usage == null
            ? null
            : MenuBadge('${usage.planName} Plan', tone: MenuTone.blue, pad: 12),
        body: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              if (usage != null)
                _Balance(usage)
              else if (summary.hasError)
                TextButton(
                    onPressed: () => ref.invalidate(usageSummaryProvider),
                    child: const Text('Retry loading usage'))
              else
                const SvaramSyncBanner(
                    message: 'Syncing monthly balance and plan details...'),
              const SizedBox(height: 14),
              const SubscriptionPlansSection(),
            ]));
  }
}

class _Balance extends ConsumerWidget {
  const _Balance(this.usage);
  final UsageSummaryModel usage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(transcriptHistoryProvider.select((value) =>
        value.valueOrNull?.fold<int>(
            0,
            (count, item) =>
                count +
                RegExp(r'\S+').allMatches(item.transcriptText).length)));
    final summary =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Remaining balance',
          style: menuText(12, FontWeight.w600, color: context.muted)),
      const SizedBox(height: 4),
      Text('${usage.remainingMinutes} min',
          style: menuText(30, FontWeight.w700,
              family: 'Rubik', color: context.ink, height: 1.2)),
      const SizedBox(height: 4),
      Text('${usage.monthlyAllowanceMinutes} minutes monthly allowance',
          style: menuText(14, FontWeight.w500, color: context.muted)),
    ]);
    final ring = SizedBox.square(
        dimension: 80,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.square(
              dimension: 64,
              child: CircularProgressIndicator(
                  value: usage.remainingRatio,
                  strokeCap: StrokeCap.round,
                  strokeWidth: 8,
                  backgroundColor: context.menuDark
                      ? context.line
                      : MenuTone.gray.background,
                  color: context.action)),
          SizedBox(
              width: 50,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${(usage.remainingRatio * 100).round()}%',
                      style: menuText(14, FontWeight.w700,
                          family: 'Rubik', color: context.ink)))),
        ]));
    return MenuCard(
        child: Column(children: [
      Row(children: [
        Expanded(child: summary),
        const SizedBox(width: 10),
        ring
      ]),
      const SizedBox(height: 16),
      Divider(height: 1, color: context.line),
      const SizedBox(height: 12),
      Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: context.subtle, borderRadius: BorderRadius.circular(10)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, children: [
              Text('Total Words',
                  style: menuText(12, FontWeight.w600, color: context.muted)),
              Text('Recent saved transcripts',
                  style: menuText(12, FontWeight.w500, color: context.muted)),
            ]),
            const SizedBox(height: 6),
            Text(
                words == null
                    ? '—'
                    : NumberFormat.decimalPattern('en_US').format(words),
                style: menuText(20, FontWeight.w700,
                    family: 'Rubik', color: context.ink)),
          ])),
    ]));
  }
}
