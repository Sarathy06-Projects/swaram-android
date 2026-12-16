import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/svaram_theme.dart';
import '../authentication/auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _minDelayTimer;
  bool _delayElapsed = false;

  @override
  void initState() {
    super.initState();
    _minDelayTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      _delayElapsed = true;
      _navigateIfReady(ref.read(authControllerProvider));
    });
  }

  void _navigateIfReady(AuthState auth) {
    if (!_delayElapsed || !mounted) return;
    if (auth.status == AuthStatus.authenticated || auth.status == AuthStatus.testing) {
      context.go('/home');
    } else if (auth.status == AuthStatus.unauthenticated) {
      context.go('/onboarding');
    }
  }

  @override
  void dispose() {
    _minDelayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      _navigateIfReady(next);
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final statusLabel = switch (auth.status) {
      AuthStatus.initializing =>
        auth.statusMessage ?? 'Restoring encrypted session...',
      AuthStatus.authenticating =>
        auth.statusMessage ?? 'Verifying your account...',
      AuthStatus.authenticated || AuthStatus.testing => 'Opening your workspace...',
      AuthStatus.unauthenticated => 'Ready to get started',
    };

    return SvaramAmbientScaffold(
      body: Column(
            children: [
              const Spacer(),
              Center(
                child: Container(
                  width: 88,
                  height: 88,
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: isDark ? SvaramTheme.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: isDark
                          ? SvaramTheme.darkBorder
                          : SvaramTheme.borderNeutral,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: SvaramTheme.primaryBlue.withValues(alpha: 0.16),
                        blurRadius: 26,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    'assets/images/swaram_logo_nobg.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Swaram',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Your voice. Everywhere.',
                style: TextStyle(
                  fontSize: 15,
                  color: textSecondary,
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(48, 0, 48, 32),
                child: Column(
                  children: [
                    SizedBox(
                      width: 148,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          backgroundColor:
                              SvaramTheme.primaryBlue.withValues(alpha: 0.14),
                          color: SvaramTheme.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      statusLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
    );
  }
}
