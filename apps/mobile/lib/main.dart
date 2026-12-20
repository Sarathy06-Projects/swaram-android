import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/providers.dart';
import 'core/theme/svaram_theme.dart';
import 'routing/app_router.dart';
import 'features/authentication/auth_controller.dart';
import 'features/subscription/billing_controller.dart';
import 'features/widgets/widget_bridge.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: SvaramApp()));
}

class SvaramApp extends ConsumerStatefulWidget {
  const SvaramApp({super.key});

  @override
  ConsumerState<SvaramApp> createState() => _SvaramAppState();
}

class _SvaramAppState extends ConsumerState<SvaramApp> {
  AppLifecycleListener? _widgetLifecycle;
  StreamSubscription<Map<String, dynamic>>? _widgetEvents;
  bool _checkingWidgetRequest = false;

  @override
  void initState() {
    super.initState();
    if (!androidHomeWidgetEnabled) return;
    _widgetLifecycle = AppLifecycleListener(onResume: _openRecordingFromWidget);
    _widgetEvents = ref.read(nativeBridgeProvider).recordingEvents.listen((event) {
      if (event['type'] == 'widget_record') _openRecordingFromWidget();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _openRecordingFromWidget());
  }

  Future<void> _openRecordingFromWidget() async {
    if (!mounted || _checkingWidgetRequest ||
        !ref.read(authControllerProvider).isAuthenticated) {
      return;
    }
    _checkingWidgetRequest = true;
    try {
      final requested = await const WidgetBridge().hasRecordRequest();
      if (!requested || !mounted ||
          !ref.read(authControllerProvider).isAuthenticated) {
        return;
      }
      final request = DateTime.now().microsecondsSinceEpoch;
      ref.read(appRouterProvider).go('/home?widgetRecord=$request');
    } on PlatformException {
      // A widget launch is optional when the native channel is unavailable.
    } finally {
      _checkingWidgetRequest = false;
    }
  }

  @override
  void dispose() {
    _widgetLifecycle?.dispose();
    _widgetEvents?.cancel();
    super.dispose();
  }

  // Light-only release. Leave saved preferences untouched for future use.
//   static const String _themeStorageKey = 'theme_mode_v1';
//   bool _hydrated = false;

//   @override
//   void initState() {
//     super.initState();
//     Future.microtask(_loadSavedTheme);
//   }

//   Future<void> _loadSavedTheme() async {
//     try {
//       final saved =
//           await ref.read(sessionStorageProvider).readValue(_themeStorageKey);
//       if (!mounted) return;
//       final parsed = switch (saved) {
//         'light' => ThemeMode.light,
//         'dark' => ThemeMode.dark,
//         'system' => ThemeMode.system,
//         _ => null,
//       };
//       if (parsed != null && ref.read(themeModeProvider) == ThemeMode.system) {
//         ref.read(themeModeProvider.notifier).state = parsed;
//       }
//     } catch (_) {
//       // Fall back to system default cleanly.
//     } finally {
//       _hydrated = true;
//     }
//   }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    if (androidHomeWidgetEnabled) {
      ref.listen(authControllerProvider.select((auth) => auth.isAuthenticated),
          (_, signedIn) {
        if (signedIn) _openRecordingFromWidget();
      });
    }
    if (ref.watch(authControllerProvider.select((a) => a.session != null))) {
      ref.watch(billingControllerProvider.notifier);
    }
//     final themeMode = ref.watch(themeModeProvider);

//     ref.listen<ThemeMode>(themeModeProvider, (_, next) {
//       if (!_hydrated) return;
//       ref.read(sessionStorageProvider).saveValue(_themeStorageKey, next.name);
//     });

    return MaterialApp.router(
      title: 'Swaram',
      debugShowCheckedModeBanner: false,
      theme: SvaramTheme.light(),
//       darkTheme: SvaramTheme.dark(),
//       themeMode: themeMode,
      themeMode: ThemeMode.light,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SvaramTheme.statusBar,
        child: child!,
      ),
      routerConfig: router,
    );
  }
}
