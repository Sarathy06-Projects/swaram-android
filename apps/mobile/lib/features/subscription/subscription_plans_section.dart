import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/svaram_theme.dart';
import '../../app/providers.dart';
import '../../shared/widgets/menu_style.dart';
import '../usage/usage_controller.dart';
import 'billing_controller.dart';

class SubscriptionPlansSection extends ConsumerWidget {
  const SubscriptionPlansSection({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billing = ref.watch(billingControllerProvider);
    final usage = ref.watch(usageSummaryProvider).valueOrNull;
    Widget paidPlan(String name) {
      final annual = name == 'Max';
      final plan = usage?.plans[name];
      final price = billing.productFor(plan)?.price;
      final current = usage?.planName == name;
      final minutes = plan?.minutes ?? (annual ? 200 : 180);
      final purchasable = price != null &&
          billing.isAvailable &&
          usage != null &&
          !usage.isPaid;
      final period = annual ? 'year' : 'month';
      return _Plan(
        name: name,
        tag: current
            ? 'Current plan'
            : annual
                ? 'Annual'
                : 'Monthly',
        detail: annual ? 'Billed yearly' : 'Billed monthly',
        price: price ?? '—',
        icon: annual ? LucideIcons.sparkles : LucideIcons.crown,
        features: [
          '$minutes Minutes/month',
          'Up to 3 hours per recording, within your balance',
          'Full saved transcript history',
          'Unused minutes reset monthly',
        ],
        action:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (purchasable)
            Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Automatically renews at $price per $period until canceled. Cancel in Google Play.',
                  style: menuText(12, FontWeight.w500,
                      color:
                          annual ? MenuTone.purple.foreground : context.muted),
                )),
          FilledButton(
            style: menuButton(context),
            onPressed: !purchasable || billing.isLoading
                ? null
                : () =>
                    ref.read(billingControllerProvider.notifier).purchase(name),
            child: Text(
                current
                    ? 'Current plan'
                    : billing.isLoading
                        ? 'Checking Google Play…'
                        : usage?.isPaid == true
                            ? 'Manage in Google Play'
                            : purchasable
                                ? 'Upgrade to $name'
                                : '$name unavailable',
                textAlign: TextAlign.center),
          ),
        ]),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Say more. Type less.',
                maxLines: 1,
                softWrap: false,
                style: menuText(24, FontWeight.w400,
                    color: context.ink,
                    family: 'DMSerifDisplay',
                    height: 1.25))),
        const SizedBox(height: 4),
        Text('Choose a plan for your voice typing.',
            textAlign: TextAlign.center,
            style: menuText(14, FontWeight.w500, color: context.muted)),
        const SizedBox(height: 16),
        paidPlan('Pro'),
        const SizedBox(height: 12),
        paidPlan('Max'),
        const SizedBox(height: 12),
        _Plan(
            name: 'Free',
            tag: usage?.planName == 'Free' ? 'Current plan' : null,
            detail: 'For casual daily notes',
            price: 'Included',
            icon: LucideIcons.layers,
            features: [
              '${usage?.plans['Free']?.minutes ?? 15} Minutes/month · 2-min recording limit',
              '5 most recent saved transcripts',
            ]),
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
        TextButton(
          onPressed: () async {
            try {
              await ref.read(nativeBridgeProvider).manageSubscriptions();
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text(
                      'Open Google Play → Payments & subscriptions → Subscriptions.'),
                ));
              }
            }
          },
          child: const Text('Manage or cancel subscriptions'),
        ),
        if (!billing.isLoading &&
            (billing.products.isEmpty || billing.errorMessage != null))
          TextButton(
              onPressed: () => ref.invalidate(billingControllerProvider),
              child: const Text('Retry Google Play')),
        Center(
          child: TextButton(
            onPressed: billing.isLoading || !billing.isAvailable
                ? null
                : () => ref
                    .read(billingControllerProvider.notifier)
                    .restorePurchases(),
            child: Text(
              'Restore purchases',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.action,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan(
      {required this.name,
      required this.tag,
      required this.detail,
      required this.price,
      required this.icon,
      required this.features,
      this.action});
  final String name, detail, price;
  final String? tag;
  final IconData icon;
  final List<String> features;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final pro = name == 'Pro', max = name == 'Max';
    final ink = max ? MenuTone.purple.foreground : context.ink;
    final muted = max ? ink : context.muted;
    final priceLabel =
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(price,
          style: menuText(20, FontWeight.w600, family: 'Rubik', color: ink)),
      if (price != '—' && price != 'Included')
        Text(max ? '/year' : '/month',
            style: menuText(12, FontWeight.w600, color: muted)),
    ]);
    return MenuCard(
        radius: action == null ? 24 : 28,
        highlight: pro,
        color: max ? MenuTone.purple.background : null,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LayoutBuilder(builder: (context, box) {
            final compact =
                box.maxWidth / MediaQuery.textScalerOf(context).scale(1) <
                        290 ||
                    price.length > 8;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: EdgeInsets.only(top: action == null ? 4 : 12),
                  child: MenuIcon(
                      icon,
                      pro
                          ? MenuTone.blue
                          : max
                              ? MenuTone.purple
                              : MenuTone.gray,
                      white: max,
                      size: action == null ? 40 : 44)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(name,
                              style: menuText(
                                  action == null ? 16 : 18,
                                  action == null
                                      ? FontWeight.w600
                                      : FontWeight.w700,
                                  color: ink)),
                          if (tag != null)
                            MenuBadge(tag!,
                                tone: pro
                                    ? MenuTone.gold
                                    : max
                                        ? MenuTone.purple
                                        : MenuTone.gray,
                                white: max),
                        ]),
                    const SizedBox(height: 4),
                    Text(detail,
                        style: menuText(14, FontWeight.w500, color: muted)),
                    if (compact)
                      Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              price == '—' || price == 'Included'
                                  ? price
                                  : '$price / ${max ? "year" : "month"}',
                              style: menuText(16, FontWeight.w600,
                                  color: ink, family: 'Rubik'))),
                  ])),
              if (!compact) ...[const SizedBox(width: 6), priceLabel],
            ]);
          }),
          SizedBox(height: action == null ? 8 : 12),
          for (final feature in features)
            Padding(
                padding: EdgeInsets.symmetric(vertical: action == null ? 2 : 4),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                              pro ? LucideIcons.circleCheck : LucideIcons.check,
                              size: 16,
                              color: pro ? context.action : ink)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(feature,
                              style:
                                  menuText(14, FontWeight.w500, color: ink))),
                    ])),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]));
  }
}
