import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/svaram_theme.dart';

enum SvaramNavTab {
  home('/home', 'Home', Icons.home_rounded),
  usage('/usage', 'Usage', Icons.pie_chart_outline_rounded),
  notes('/notes', 'Notes', Icons.sticky_note_2_outlined),
  settings('/settings', 'Settings', Icons.settings_outlined);

  const SvaramNavTab(this.route, this.label, this.icon);

  final String route;
  final String label;
  final IconData icon;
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: SvaramNavTab.values.map((tab) {
                  final active = tab == currentTab;
                  return Expanded(
                    flex: active ? 3 : 2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: active ? null : () => context.go(tab.route),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: active ? activeColor : Colors.transparent,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              tab.icon,
                              size: 18,
                              color: active ? Colors.white : inactiveColor,
                            ),
                            if (active) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  tab.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.fade,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
