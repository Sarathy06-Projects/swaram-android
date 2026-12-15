import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/authentication/auth_controller.dart';
import '../features/authentication/sign_in_screen.dart';
import '../features/history/history_screen.dart';
import '../features/history/transcription_detail_screen.dart';
import '../features/home/home_screen.dart';
import '../features/languages/languages_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/splash_screen.dart';
import '../features/permissions/permissions_screen.dart';
import '../features/recording/recording_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/snippets/new_note_screen.dart';
import '../features/snippets/snippets_screen.dart';
import '../features/subscription/subscription_screen.dart';
import '../features/transcription/processing_screen.dart';
import '../features/transcription/transcription_result_screen.dart';
import '../features/usage/usage_controller.dart';
import '../features/usage/usage_screen.dart';

CustomTransitionPage<void> _fluidTabPage(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.016),
            end: Offset.zero,
          ).animate(curved),
          child: pageChild,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _fluidPushPage(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, pageChild) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: Tween<double>(begin: 0.72, end: 1.0).animate(curved),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: pageChild,
        ),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authControllerProvider);

  return GoRouter(
    initialLocation: '/',
    redirect: (BuildContext context, GoRouterState state) {
      final path = state.uri.path;
      final publicPaths = {'/', '/onboarding', '/sign-in'};

      if (auth.status == AuthStatus.initializing) {
        return path == '/' ? null : '/';
      }

      if (!auth.isAuthenticated && !publicPaths.contains(path)) {
        return '/sign-in';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (_, state) => _fluidTabPage(state, const SplashScreen()),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (_, state) =>
            _fluidTabPage(state, const OnboardingScreen()),
      ),
      GoRoute(
        path: '/sign-in',
        pageBuilder: (_, state) => _fluidTabPage(state, const SignInScreen()),
      ),
      GoRoute(
        path: '/permissions',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const PermissionsScreen()),
      ),
      GoRoute(
        path: '/home',
        pageBuilder: (_, state) => _fluidTabPage(state, const HomeScreen()),
      ),
      GoRoute(
        path: '/dashboard',
        pageBuilder: (_, state) => _fluidTabPage(state, const HomeScreen()),
      ),
      GoRoute(
        path: '/recording',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const RecordingScreen()),
      ),
      GoRoute(
        path: '/processing',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const ProcessingScreen()),
      ),
      GoRoute(
        path: '/result',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const TranscriptionResultScreen()),
      ),
      GoRoute(
        path: '/history',
        pageBuilder: (_, state) => _fluidPushPage(state, const HistoryScreen()),
      ),
      GoRoute(
        path: '/history/:id',
        pageBuilder: (_, state) => _fluidPushPage(
          state,
          TranscriptionDetailScreen(
            transcriptId: state.pathParameters['id'] ?? '',
            item: state.extra as TranscriptItem?,
          ),
        ),
      ),
      GoRoute(
        path: '/usage',
        pageBuilder: (_, state) => _fluidTabPage(state, const UsageScreen()),
      ),
      GoRoute(
        path: '/subscription',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const SubscriptionScreen()),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (_, state) => _fluidTabPage(state, const SettingsScreen()),
      ),
      GoRoute(
        path: '/languages',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const LanguagesScreen()),
      ),
      GoRoute(
        path: '/notifications',
        pageBuilder: (_, state) =>
            _fluidPushPage(state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/notes',
        pageBuilder: (_, state) => _fluidTabPage(state, const SnippetsScreen()),
      ),
      GoRoute(
        path: '/notes/new',
        pageBuilder: (_, state) => _fluidPushPage(state, const NewNoteScreen()),
      ),
      GoRoute(
        path: '/snippets',
        pageBuilder: (_, state) => _fluidTabPage(state, const SnippetsScreen()),
      ),
    ],
  );
});
