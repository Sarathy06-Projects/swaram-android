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
      GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/sign-in', builder: (_, __) => const SignInScreen()),
      GoRoute(path: '/permissions', builder: (_, __) => const PermissionsScreen()),
      GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
      GoRoute(path: '/dashboard', builder: (_, __) => const HomeScreen()),
      GoRoute(path: '/recording', builder: (_, __) => const RecordingScreen()),
      GoRoute(path: '/processing', builder: (_, __) => const ProcessingScreen()),
      GoRoute(path: '/result', builder: (_, __) => const TranscriptionResultScreen()),
      GoRoute(path: '/history', builder: (_, __) => const HistoryScreen()),
      GoRoute(
        path: '/history/:id',
        builder: (_, state) => TranscriptionDetailScreen(
          transcriptId: state.pathParameters['id'] ?? '',
          item: state.extra as TranscriptItem?,
        ),
      ),
      GoRoute(path: '/usage', builder: (_, __) => const UsageScreen()),
      GoRoute(path: '/subscription', builder: (_, __) => const SubscriptionScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(path: '/languages', builder: (_, __) => const LanguagesScreen()),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/notes', builder: (_, __) => const SnippetsScreen()),
      GoRoute(path: '/notes/new', builder: (_, __) => const NewNoteScreen()),
      GoRoute(path: '/snippets', builder: (_, __) => const SnippetsScreen()),
    ],
  );
});
