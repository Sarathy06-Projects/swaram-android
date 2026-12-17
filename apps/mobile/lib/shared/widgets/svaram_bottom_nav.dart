import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/svaram_theme.dart';

enum SvaramNavTab {
  home('/home', 'Home', Icons.home_outlined, Icons.home_rounded),
  usage('/usage', 'Usage', Icons.analytics_outlined, Icons.analytics_rounded),
  notes('/notes', 'Notes', Icons.note_alt_outlined, Icons.note_alt_rounded),
  settings('/settings', 'Settings', Icons.tune_outlined, Icons.tune_rounded);

  const SvaramNavTab(
    this.route,
    this.label,
    this.icon,
    this.activeIcon,
  );

  final String route;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class SvaramBottomNav extends StatelessWidget {
  const SvaramBottomNav({
    super.key,
    required this.currentTab,
  });

  final SvaramNavTab currentTab;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final activeColor =
        isDark ? SvaramTheme.primaryBlue : SvaramTheme.textPrimary;
    final inactiveColor =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: SvaramNavTab.values.map((tab) {
                  final active = tab == currentTab;
                  return _FluidNavPillItem(
                    tab: tab,
                    active: active,
                    activeColor: activeColor,
                    inactiveColor: inactiveColor,
                    onTap: active ? null : () => context.go(tab.route),
                  );
                }).toList(growable: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FluidNavPillItem extends StatelessWidget {
  const _FluidNavPillItem({
    required this.tab,
    required this.active,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final SvaramNavTab tab;
  final bool active;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: active ? 160.0 : 100.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, flexValue, child) {
        return Expanded(
          flex: flexValue.round(),
          child: child!,
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: active ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.06 : 1.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: Icon(
                    active ? tab.activeIcon : tab.icon,
                    key: ValueKey('${tab.name}_$active'),
                    size: 18,
                    color: active ? Colors.white : inactiveColor,
                  ),
                ),
              ),
              Flexible(
                  child: AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                clipBehavior: Clip.hardEdge,
                child: active
                    ? Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tab.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.1,
                              ),
                            )),
                      )
                    : const SizedBox.shrink(),
              )),
            ],
          ),
        ),
      ),
    );
  }
}
