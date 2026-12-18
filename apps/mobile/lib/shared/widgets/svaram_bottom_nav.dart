import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum SvaramNavTab {
  home('/home', 'Home', LucideIcons.house),
  usage('/usage', 'Usage', LucideIcons.chartColumn),
  notes('/notes', 'Notes', LucideIcons.notebookPen),
  settings('/settings', 'Settings', LucideIcons.settings);

  const SvaramNavTab(this.route, this.label, this.icon);

  final String route;
  final String label;
  final IconData icon;
}

class SvaramBottomNav extends StatelessWidget {
  const SvaramBottomNav({super.key, required this.currentTab});

  final SvaramNavTab currentTab;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  for (final tab in SvaramNavTab.values)
                    Expanded(
                      flex: tab == currentTab ? 17 : 10,
                      child: _NavItem(tab: tab, selected: tab == currentTab),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected});

  final SvaramNavTab tab;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tab.label,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? const Color(0xff1d1e29) : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: selected ? null : () => context.go(tab.route),
          child: ExcludeSemantics(
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(tab.icon,
                        size: 23,
                        color: selected ? Colors.white : Colors.black),
                    if (selected) ...[
                      const SizedBox(width: 9),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tab.label,
                            maxLines: 1,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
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
