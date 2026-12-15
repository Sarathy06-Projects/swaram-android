import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../usage/usage_controller.dart';
import 'auth_controller.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _preparingWorkspace = false;

  Future<void> _onAuthenticated() async {
    setState(() => _preparingWorkspace = true);
    try {
      ref.invalidate(usageSummaryProvider);
      ref.invalidate(transcriptHistoryProvider);
      await ref.read(languagePreferencesProvider.notifier).loadFromServer();
      await ref.read(permissionControllerProvider.notifier).refresh();
      if (!mounted) return;
      final perms = ref.read(permissionControllerProvider).snapshot;
      context.go(perms.allCompleted ? '/home' : '/permissions');
    } finally {
      if (mounted) {
        setState(() => _preparingWorkspace = false);
      }
    }
  }

  List<SvaramLoaderStep> _buildAuthSteps(AuthState auth) {
    final stage = _preparingWorkspace ? AuthLoadingStage.none : auth.loadingStage;

    if (_preparingWorkspace) {
      return const [
        SvaramLoaderStep(
          title: 'Google account',
          subtitle: 'Account selected cleanly',
          status: SvaramStepStatus.completed,
        ),
        SvaramLoaderStep(
          title: 'Verifying session',
          subtitle: 'Security handshake verified',
          status: SvaramStepStatus.completed,
        ),
        SvaramLoaderStep(
          title: 'Loading workspace',
          subtitle: 'Fetching usage quota, language prefs & permissions...',
          status: SvaramStepStatus.active,
        ),
      ];
    }

    final googleDone = stage == AuthLoadingStage.verifyingBackend ||
        stage == AuthLoadingStage.persistingSession;

    return [
      SvaramLoaderStep(
        title: 'Google account',
        subtitle: googleDone
            ? 'Google credentials received'
            : 'Choose your Google account in the prompt...',
        status: googleDone ? SvaramStepStatus.completed : SvaramStepStatus.active,
      ),
      SvaramLoaderStep(
        title: 'Verifying session',
        subtitle: stage == AuthLoadingStage.persistingSession
            ? 'Svaram session verified'
            : (stage == AuthLoadingStage.verifyingBackend
                ? 'Validating Google identity & issuing secure token...'
                : 'Waiting for Google sign-in'),
        status: stage == AuthLoadingStage.persistingSession
            ? SvaramStepStatus.completed
            : (stage == AuthLoadingStage.verifyingBackend
                ? SvaramStepStatus.active
                : SvaramStepStatus.pending),
      ),
      SvaramLoaderStep(
        title: 'Loading workspace',
        subtitle: stage == AuthLoadingStage.persistingSession
            ? 'Securing encrypted session on your phone...'
            : 'Syncs quota, language prefs & setup status',
        status: stage == AuthLoadingStage.persistingSession
            ? SvaramStepStatus.active
            : SvaramStepStatus.pending,
      ),
    ];
  }

  String _buttonLabel(AuthState auth) {
    if (_preparingWorkspace) return 'Preparing your workspace...';
    return switch (auth.loadingStage) {
      AuthLoadingStage.googleAccountPicker => 'Connecting to Google...',
      AuthLoadingStage.verifyingBackend => 'Verifying account...',
      AuthLoadingStage.persistingSession => 'Securing session...',
      _ => 'Signing in...',
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final isLoading =
        auth.status == AuthStatus.authenticating || _preparingWorkspace;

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
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 520,
                    minHeight: viewport.maxHeight,
                  ),
                  child: IntrinsicHeight(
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
                    if (isLoading) ...[
                      const SizedBox(height: 22),
                      SvaramStepLoaderCard(
                        key: const Key('signin_step_loader'),
                        steps: _buildAuthSteps(auth),
                      ),
                    ] else if (auth.errorMessage != null) ...[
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
                              if (ok && mounted) {
                                await _onAuthenticated();
                              }
                            },
                      child: isLoading
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(_buttonLabel(auth)),
                              ],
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
                                if (ok && mounted) {
                                  await _onAuthenticated();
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
          ),
        ),
      ),
    );
  }
}
