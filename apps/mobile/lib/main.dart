import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/providers.dart';
import 'core/theme/svaram_theme.dart';
import 'routing/app_router.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: SvaramApp()));
}

class SvaramApp extends ConsumerWidget {
  const SvaramApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Swaram',
      debugShowCheckedModeBanner: false,
      theme: SvaramTheme.light(),
      darkTheme: SvaramTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
