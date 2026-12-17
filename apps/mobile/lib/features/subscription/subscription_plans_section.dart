import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart';
import '../usage/usage_controller.dart';
import 'billing_controller.dart';

class SubscriptionPlansSection extends ConsumerWidget {
  const SubscriptionPlansSection({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billing = ref.watch(billingControllerProvider);
    final usage = ref.watch(usageSummaryProvider).valueOrNull;
    final isPro = usage?.planName == 'Pro';
    final priceAmount =
        billing.products.isNotEmpty ? billing.products.first.price : r'$19.99';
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
        Text('Unlock more voice typing with Swaram Pro.',
            textAlign: TextAlign.center,
            style: menuText(14, FontWeight.w500, color: context.muted)),
        const SizedBox(height: 16),
        _Plan(
            name: 'Pro',
            tag: isPro ? 'Current plan' : 'Most popular',
            detail: 'For daily voice productivity',
            price: priceAmount,
            icon: LucideIcons.crown,
            features: const [
              '180 Minutes/month',
              '50+ language support & multilingual mode',
              'Continuous recording & full history',
              'Priority support & no ads'
            ],
            action: FilledButton(
                style: menuButton(context),
                onPressed: billing.isLoading || isPro
                    ? null
                    : () => ref
                        .read(billingControllerProvider.notifier)
                        .purchasePro(),
                child: Text(
                    isPro
                        ? 'Current plan'
                        : billing.isLoading
                            ? 'Connecting to Play Store…'
                            : 'Upgrade to Pro',
                    textAlign: TextAlign.center))),
        const SizedBox(height: 12),
        // The design includes Max. There is no matching Play product.
        _Plan(
            name: 'Max',
            tag: 'Yearly Plan',
            detail: 'For creators & power users',
            price: r'$34.99',
            icon: LucideIcons.sparkles,
            features: const ['Everything from Pro', '2,500 Minutes/Year'],
            action: FilledButton(
                style: menuButton(context, white: true).copyWith(
                    backgroundColor: const WidgetStatePropertyAll(Colors.white),
                    foregroundColor:
                        WidgetStatePropertyAll(MenuTone.purple.foreground)),
                onPressed: null,
                child: const Text('Max unavailable'))),
        const SizedBox(height: 12),
        _Plan(
            name: 'Free',
            tag: usage?.planName == 'Free' ? 'Current plan' : null,
            detail: 'For casual daily notes',
            price: r'$0',
            icon: LucideIcons.layers,
            features: const [
              '15 Minutes/month · 2-min recording limit',
              'Tamil · Tanglish floating assistant'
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
        Text(
          'Renews monthly at $priceAmount via Google Play. Cancel anytime in Play Store settings.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: context.muted,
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
      Text(max ? '/Year' : '/month',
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
                          child: Text('$price / ${max ? "year" : "month"}',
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
