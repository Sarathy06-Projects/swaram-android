import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/network/api_client.dart';
import '../../core/services/native_bridge.dart';
import '../authentication/auth_controller.dart';

class LanguagePreferencesState {
  const LanguagePreferencesState({
    this.preferredLanguage = 'multi',
    this.autoPunctuation = true,
    this.autoCapitalization = true,
    this.historyEnabled = true,
    this.hapticFeedback = true,
    this.floatingEnabled = false,
    this.recentlyUsed = const ['ta', 'hi'],
    this.isSaving = false,
  });

  final String preferredLanguage;
  final bool autoPunctuation;
  final bool autoCapitalization;
  final bool historyEnabled;
  final bool hapticFeedback;
  final bool floatingEnabled;
  final List<String> recentlyUsed;
  final bool isSaving;

  LanguagePreferencesState copyWith({
    String? preferredLanguage,
    bool? autoPunctuation,
    bool? autoCapitalization,
    bool? historyEnabled,
    bool? hapticFeedback,
    bool? floatingEnabled,
    List<String>? recentlyUsed,
    bool? isSaving,
  }) {
    return LanguagePreferencesState(
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      autoPunctuation: autoPunctuation ?? this.autoPunctuation,
      autoCapitalization: autoCapitalization ?? this.autoCapitalization,
      historyEnabled: historyEnabled ?? this.historyEnabled,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      floatingEnabled: floatingEnabled ?? this.floatingEnabled,
      recentlyUsed: recentlyUsed ?? this.recentlyUsed,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

class LanguagePreferencesController
    extends StateNotifier<LanguagePreferencesState> {
  LanguagePreferencesController(this._ref, this._api, this._bridge)
      : super(const LanguagePreferencesState());

  final Ref _ref;
  final ApiClient _api;
  final NativeBridge _bridge;

  Future<void> loadFromServer() async {
    if (_ref.read(authControllerProvider).status != AuthStatus.authenticated) {
      return;
    }
    try {
      final data = await _api.get('/api/user');
      final prefs = data['preferences'] as Map<String, dynamic>?;
      if (prefs != null) {
        state = state.copyWith(
          preferredLanguage: (prefs['preferredLanguage'] as String?) ?? 'multi',
          autoPunctuation: (prefs['autoPunctuation'] as bool?) ?? true,
          autoCapitalization: (prefs['autoCapitalization'] as bool?) ?? true,
          historyEnabled: (prefs['historyEnabled'] as bool?) ?? true,
          hapticFeedback: (prefs['hapticFeedback'] as bool?) ?? true,
          floatingEnabled: (prefs['floatingEnabled'] as bool?) ?? false,
        );
        await _syncToNative();
      }
    } catch (_) {
      // Keep local values when offline
    }
  }

  Future<void> setLanguage(String code) async {
    final mode = code == 'multi' ? 'multilingual' : 'specific';
    final recent = code == 'multi'
        ? state.recentlyUsed
        : [code, ...state.recentlyUsed.where((c) => c != code)].take(3).toList();
    state = state.copyWith(
      preferredLanguage: code,
      recentlyUsed: recent,
      isSaving: true,
    );
    await _syncToNative();
    await _patchRemote({'preferredLanguage': code, 'transcriptionLanguageMode': mode});
  }

  Future<void> setAutoPunctuation(bool enabled) async {
    state = state.copyWith(autoPunctuation: enabled, isSaving: true);
    await _syncToNative();
    await _patchRemote({'autoPunctuation': enabled});
  }

  Future<void> setHistoryEnabled(bool enabled) async {
    state = state.copyWith(historyEnabled: enabled, isSaving: true);
    await _syncToNative();
    await _patchRemote({'historyEnabled': enabled});
  }

  Future<void> setHapticFeedback(bool enabled) async {
    state = state.copyWith(hapticFeedback: enabled, isSaving: true);
    await _syncToNative();
    await _patchRemote({'hapticFeedback': enabled});
  }

  Future<void> setFloatingEnabled(bool enabled) async {
    state = state.copyWith(floatingEnabled: enabled);
    await _patchRemote({'floatingEnabled': enabled});
  }

  Future<void> _syncToNative() async {
    await _bridge.syncNativeState(
      preferredLanguage: state.preferredLanguage,
      autoPunctuation: state.autoPunctuation,
      saveHistory: state.historyEnabled,
      hapticFeedback: state.hapticFeedback,
    );
  }

  Future<void> _patchRemote(Map<String, dynamic> data) async {
    if (_ref.read(authControllerProvider).status != AuthStatus.authenticated) {
      state = state.copyWith(isSaving: false);
      return;
    }
    try {
      await _api.patch('/api/user', data: data);
    } catch (_) {
      // Preserve local preference even when offline
    } finally {
      state = state.copyWith(isSaving: false);
    }
  }
}

final languagePreferencesProvider = StateNotifierProvider<
    LanguagePreferencesController, LanguagePreferencesState>((ref) {
  return LanguagePreferencesController(
    ref,
    ref.watch(apiClientProvider),
    ref.watch(nativeBridgeProvider),
  );
});
