import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:svaram/shared/widgets/svaram_bottom_nav.dart';

void main() {
  testWidgets('bottom navigation fills the bottom inset and switches tabs',
      (tester) async {
    final router = GoRouter(initialLocation: '/home', routes: [
      for (final tab in SvaramNavTab.values)
        GoRoute(
            path: tab.route,
            builder: (_, __) => Scaffold(
                  bottomNavigationBar: SvaramBottomNav(currentTab: tab),
                )),
    ]);
    addTearDown(router.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    tester.view.padding = FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    for (final tab in SvaramNavTab.values) {
      await tester.tap(find.byIcon(tab.icon));
      await tester.pumpAndSettle();
      expect(find.text(tab.label), findsOneWidget);
      final bar = find.byType(SvaramBottomNav);
      expect(find.descendant(of: bar, matching: find.byType(Text)),
          findsOneWidget);
      final surface = tester.getRect(
          find.descendant(of: bar, matching: find.byType(Material)).first);
      expect(surface.bottomLeft, const Offset(0, 600));
      expect(surface.width, 320);
      expect(tester.getRect(find.byIcon(tab.icon)).bottom, lessThan(576));
    }
  });
}
