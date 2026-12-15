import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/svaram_theme.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../usage/usage_controller.dart';
import 'auth_controller.dart';

class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  Future<void> _onAuthenticated(BuildContext context, WidgetRef ref) async {
    ref.invalidate(usageSummaryProvider);
    ref.invalidate(transcriptHistoryProvider);
    await ref.read(languagePreferencesProvider.notifier).loadFromServer();
    await ref.read(permissionControllerProvider.notifier).refresh();
    if (!context.mounted) return;
    final perms = ref.read(permissionControllerProvider).snapshot;
    context.go(perms.allCompleted ? '/home' : '/permissions');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final isLoading = auth.status == AuthStatus.authenticating;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF1B1830), SvaramTheme.darkBackground]
                : const [Color(0xFFF3EEFF), Color(0xFFFDF5EE)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(),
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: isDark ? SvaramTheme.darkSurface : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: SvaramTheme.primaryPurple,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Welcome to Svaram.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Sign in with Google to sync your quota, language preferences, and transcript history.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: textSecondary,
                      ),
                    ),
                    if (auth.errorMessage != null) ...[
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          auth.errorMessage!,
                          style: const TextStyle(
                            color: SvaramTheme.dangerRed,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    FilledButton(
                      onPressed: isLoading
                          ? null
                          : () async {
                              final ok = await ref
                                  .read(authControllerProvider.notifier)
                                  .signInWithGoogle();
                              if (ok && context.mounted) {
                                await _onAuthenticated(context, ref);
                              }
                            },
                      child: isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const Text(
                                    'G',
                                    style: TextStyle(
                                      color: Color(0xFF4285F4),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text('Continue with Google'),
                              ],
                            ),
                    ),
                    if (kDebugMode &&
                        (AppConfig.apiBaseUrl.contains('127.0.0.1') ||
                            AppConfig.apiBaseUrl.contains('localhost'))) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () async {
                                final ok = await ref
                                    .read(authControllerProvider.notifier)
                                    .enterTestingSession();
                                if (ok && context.mounted) {
                                  await _onAuthenticated(context, ref);
                                }
                              },
                        child: Text(
                          'Use local dev test session',
                          style: TextStyle(fontSize: 13, color: textSecondary),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      'Voice recordings are only captured when you tap record.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: textSecondary,
                      ),
                    ),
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
