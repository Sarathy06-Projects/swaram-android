import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/services/native_bridge.dart';
import '../../core/storage/secure_session_storage.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  authenticating,
  testing,
  authenticated,
}

enum AuthLoadingStage {
  none,
  restoringSession,
  googleAccountPicker,
  verifyingBackend,
  persistingSession,
}

class AuthState {
  const AuthState({
    required this.status,
    this.session,
    this.errorMessage,
    this.loadingStage = AuthLoadingStage.none,
    this.statusMessage,
  });

  const AuthState.initializing([
    String? message = 'Checking encrypted session...',
  ]) : this(
          status: AuthStatus.initializing,
          loadingStage: AuthLoadingStage.restoringSession,
          statusMessage: message,
        );
  const AuthState.unauthenticated([String? error])
      : this(status: AuthStatus.unauthenticated, errorMessage: error);
  const AuthState.authenticating([
    AuthLoadingStage stage = AuthLoadingStage.googleAccountPicker,
    String? message = 'Connecting to Google...',
  ]) : this(
          status: AuthStatus.authenticating,
          loadingStage: stage,
          statusMessage: message,
        );
  const AuthState.testing() : this(status: AuthStatus.testing);
  const AuthState.authenticated(StoredSession session)
      : this(status: AuthStatus.authenticated, session: session);

  final AuthStatus status;
  final StoredSession? session;
  final String? errorMessage;
  final AuthLoadingStage loadingStage;
  final String? statusMessage;

  bool get isAuthenticated =>
      (status == AuthStatus.authenticated && session != null) ||
      status == AuthStatus.testing;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController({
    required ApiClient apiClient,
    required SecureSessionStorage storage,
    required NativeBridge bridge,
    GoogleSignIn? googleSignIn,
    bool autoRestore = true,
  })  : _apiClient = apiClient,
        _storage = storage,
        _bridge = bridge,
        _googleSignIn = googleSignIn ??
            GoogleSignIn(
              scopes: const ['email', 'profile'],
              serverClientId: AppConfig.googleServerClientId.isEmpty
                  ? null
                  : AppConfig.googleServerClientId,
            ),
        super(const AuthState.initializing()) {
    if (autoRestore) {
      restoreSession();
    }
  }

  final ApiClient _apiClient;
  final SecureSessionStorage _storage;
  final NativeBridge _bridge;
  final GoogleSignIn _googleSignIn;

  Future<void> restoreSession() async {
    state = const AuthState.initializing('Checking encrypted session...');
    try {
      final existing = await _storage.readSession();
      if (!mounted) return;
      if (existing == null) {
        await _bridge.clearNativeSession();
        if (!mounted) return;
        state = const AuthState.unauthenticated();
        return;
      }

      final expiresAt = DateTime.tryParse(existing.expiresAt);
      if (expiresAt == null || expiresAt.isBefore(DateTime.now())) {
        await _storage.clearSession();
        await _bridge.clearNativeSession();
        if (!mounted) return;
        state = const AuthState.unauthenticated();
        return;
      }

      state = const AuthState.initializing('Syncing secure credentials...');
      await _bridge.syncNativeState(
        apiBaseUrl: AppConfig.apiBaseUrl,
        sessionToken: existing.token,
      );
      if (!mounted) return;
      state = AuthState.authenticated(existing);
    } catch (_) {
      if (!mounted) return;
      state = const AuthState.unauthenticated();
    }
  }

  /// Debug/local development convenience login calling POST /api/auth/dev-session
  /// (returns 403 in production). Never called automatically in production flows.
  Future<bool> enterTestingSession() async {
    state = const AuthState.authenticating(
      AuthLoadingStage.verifyingBackend,
      'Creating local dev session...',
    );
    try {
      final response = await _apiClient.post('/api/auth/dev-session');
      state = const AuthState.authenticating(
        AuthLoadingStage.persistingSession,
        'Saving session on device...',
      );
      final session = await _persistSessionResponse(response);
      state = AuthState.authenticated(session);
      return true;
    } on AppException catch (e) {
      await _bridge.clearNativeSession();
      state = AuthState.unauthenticated(
        '${e.message} (Ensure local API server & `adb reverse tcp:3000 tcp:3000` are running.)',
      );
      return false;
    } catch (_) {
      await _bridge.clearNativeSession();
      state = const AuthState.testing();
      return true;
    }
  }

  Future<bool> signInWithGoogle() async {
    state = const AuthState.authenticating(
      AuthLoadingStage.googleAccountPicker,
      'Waiting for Google account selection...',
    );
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        state = const AuthState.unauthenticated('Google sign-in was cancelled.');
        return false;
      }

      state = const AuthState.authenticating(
        AuthLoadingStage.verifyingBackend,
        'Verifying Google identity with Swaram...',
      );
      final auth = await account.authentication;
      final idToken = auth.idToken;
      final accessToken = auth.accessToken;

      if ((idToken == null || idToken.isEmpty) &&
          (accessToken == null || accessToken.isEmpty)) {
        state = const AuthState.unauthenticated(
          'Google Sign-In did not return an OAuth token. Check your Google Cloud OAuth setup.',
        );
        return false;
      }

      final response = await _apiClient.post(
        '/api/auth/google',
        data: {
          if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
          if (accessToken != null && accessToken.isNotEmpty)
            'accessToken': accessToken,
        },
      );

      state = const AuthState.authenticating(
        AuthLoadingStage.persistingSession,
        'Securing encrypted session on your phone...',
      );
      final session = await _persistSessionResponse(response);
      state = AuthState.authenticated(session);
      return true;
    } on AppException catch (e) {
      state = AuthState.unauthenticated(e.message);
      return false;
    } on PlatformException catch (e) {
      final details = '${e.code} ${e.message ?? ''}'.toLowerCase();
      String friendly = 'Google sign-in failed (${e.code}).';
      if (details.contains('10') || details.contains('developer')) {
        friendly =
            'Google OAuth configuration error (ApiException 10). Confirm package name com.swaram.voiceapp and debug SHA-1 match Google Cloud Console, and add your Google account to OAuth Test Users.';
      } else if (details.contains('7') || details.contains('network')) {
        friendly = 'Network error during Google sign-in. Check your internet connection.';
      } else if (details.contains('12500') || details.contains('consent')) {
        friendly =
            'Google OAuth consent error (12500). Verify OAuth Consent Screen support email and test users in Google Cloud Console.';
      } else if (details.contains('12501') || details.contains('cancel')) {
        friendly = 'Google sign-in was cancelled.';
      }
      state = AuthState.unauthenticated(friendly);
      return false;
    } catch (e) {
      state = AuthState.unauthenticated('Unable to complete Google sign-in: $e');
      return false;
    }
  }

  Future<StoredSession> _persistSessionResponse(
    Map<String, dynamic> response,
  ) async {
    final user = response['user'] as Map<String, dynamic>;
    final session = StoredSession(
      token: response['sessionToken'] as String,
      expiresAt: response['expiresAt'] as String,
      userId: user['id'] as String,
      email: user['email'] as String,
      displayName: user['displayName'] as String?,
      avatarUrl: user['avatarUrl'] as String?,
    );
    await _storage.saveSession(session);
    final prefs = response['preferences'] as Map<String, dynamic>?;
    if (prefs != null) {
      await _bridge.saveSpeechPreferences(prefs);
    }
    await _bridge.syncNativeState(
      apiBaseUrl: AppConfig.apiBaseUrl,
      sessionToken: session.token,
      preferredLanguage: (prefs?['preferredLanguage'] as String?) ?? 'en',
      autoPunctuation: prefs?['autoPunctuation'] as bool?,
      saveHistory: prefs?['historyEnabled'] as bool?,
      hapticFeedback: prefs?['hapticFeedback'] as bool?,
    );
    return session;
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut().catchError((_) => null);
    await _storage.clearSession();
    await _bridge.clearNativeSession();
    state = const AuthState.unauthenticated();
  }

  Future<void> deleteAccount() async {
    final result = await _apiClient.delete('/api/user');
    if (result['deleted'] != true) {
      throw StateError('Account deletion was not confirmed.');
    }
    try {
      await _bridge.hideOverlayBubble();
    } catch (_) {}
    await _googleSignIn.disconnect().catchError((_) => null);
    await _storage.clearSession();
    await _bridge.clearNativeSession();
    state = const AuthState.unauthenticated();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    apiClient: ref.watch(apiClientProvider),
    storage: ref.watch(sessionStorageProvider),
    bridge: ref.watch(nativeBridgeProvider),
    googleSignIn: ref.watch(googleSignInProvider),
  );
});
