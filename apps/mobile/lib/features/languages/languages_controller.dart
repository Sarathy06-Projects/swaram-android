import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/constants/languages.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/services/native_bridge.dart';
import '../../core/services/output_script_formatter.dart';
import '../authentication/auth_controller.dart';

enum SpeechSyncStatus {
  loading,
  idle,
  saving,
  saved,
  offline,
  authError,
  unsupportedLanguage,
  syncError,
}

class LanguagePreferencesState {
  LanguagePreferencesState({
    String recognitionMode = 'auto',
    String? preferredLanguage,
    this.lastFixedLanguage = kDefaultFixedLanguage,
    this.writingStyle = 'native',
    this.autoWritingStyle = 'native',
    Map<String, String>? perLanguageWritingPreferences,
    List<String> preferredLanguageHints = kDefaultLanguageHints,
    this.autoPunctuation = true,
    this.autoCapitalization = true,
    bool codeSwitchEnglish = true,
    this.indianEnglishAccent = false,
    this.customKeyterms = const [],
    this.historyEnabled = true,
    this.hapticFeedback = true,
    this.floatingEnabled = true,
    this.settingsUpdatedAt,
    this.hasPendingCloudSync = false,
    this.syncStatus = SpeechSyncStatus.idle,
    this.syncMessage,
  })  : recognitionMode = 'auto',
        preferredLanguage = null,
        codeSwitchEnglish = true,
        preferredLanguageHints = {
          'en',
          if (recognitionMode == 'fixed' &&
              preferredLanguage != null &&
              findSpeechLanguage(preferredLanguage)
                      ?.supportsNova3MultilingualHint ==
                  true)
            preferredLanguage!,
          ...preferredLanguageHints.where((c) =>
              findSpeechLanguage(c)?.supportsNova3MultilingualHint == true),
        }.toList(growable: false),
        perLanguageWritingPreferences = perLanguageWritingPreferences ??
            defaultPerLanguageWritingPreferences();

  final String recognitionMode; // 'auto' | 'fixed'
  final String?
      preferredLanguage; // 'en' | 'ta' | 'te' | 'kn' | 'ml' | 'hi' | null
  final String lastFixedLanguage;
  final String writingStyle; // 'native' | 'romanized'
  final String autoWritingStyle; // remembered policy for Automatic detection
  final Map<String, String> perLanguageWritingPreferences;
  final List<String> preferredLanguageHints;
  final bool autoPunctuation;
  final bool autoCapitalization;
  final bool codeSwitchEnglish;
  final bool indianEnglishAccent;
  final List<String> customKeyterms;
  final bool historyEnabled;
  final bool hapticFeedback;
  final bool floatingEnabled;
  final DateTime? settingsUpdatedAt;
  final bool hasPendingCloudSync;
  final SpeechSyncStatus syncStatus;
  final String? syncMessage;

  bool get isAutoMode => recognitionMode == 'auto';
  bool get isFixedMode => recognitionMode == 'fixed';
  bool get isSaving => syncStatus == SpeechSyncStatus.saving;
  bool get isLoading => syncStatus == SpeechSyncStatus.loading;

  LanguageCapability? get selectedCapability =>
      findSpeechLanguage(preferredLanguage);

  bool get showWritingStyleSection =>
      !isAutoMode && (selectedCapability?.supportsWritingStyle ?? false);

  String get compactBadge => formatCompactLanguageBadge(
        recognitionMode: recognitionMode,
        preferredLanguage: preferredLanguage,
        writingStyle: writingStyle,
        perLanguageWritingPreferences: perLanguageWritingPreferences,
        preferredLanguageHints: preferredLanguageHints,
      );

  String get summaryLine => formatSpeechSummaryLine(
        recognitionMode: recognitionMode,
        preferredLanguage: preferredLanguage,
        writingStyle: writingStyle,
        perLanguageWritingPreferences: perLanguageWritingPreferences,
        preferredLanguageHints: preferredLanguageHints,
      );

  bool isLanguageSelected(String code) {
    if (isAutoMode) {
      return preferredLanguageHints.contains(code);
    }
    return preferredLanguage == code;
  }

  String styleForLanguage(String code) {
    final cap = findSpeechLanguage(code);
    if (cap == null || !cap.supportsWritingStyle) return 'native';
    return perLanguageWritingPreferences[cap.code] ?? 'native';
  }

  SpeechLanguageSnapshot toSnapshot() => SpeechLanguageSnapshot(
        recognitionMode: recognitionMode,
        preferredLanguage: preferredLanguage,
        writingStyle: writingStyle,
        perLanguageWritingPreferences:
            Map<String, String>.from(perLanguageWritingPreferences),
        preferredLanguageHints: List<String>.from(preferredLanguageHints),
        autoCapitalization: autoCapitalization,
        autoPunctuation: autoPunctuation,
        codeSwitchEnglish: codeSwitchEnglish,
        indianEnglishAccent: indianEnglishAccent,
        customKeyterms: List<String>.from(customKeyterms),
      );

  Map<String, dynamic> toPayload({bool includeSettingsToggles = true}) => {
        'recognitionMode': recognitionMode,
        'preferredLanguage':
            recognitionMode == 'fixed' ? preferredLanguage : null,
        'writingStyle': writingStyle,
        'perLanguageWritingPreferences': perLanguageWritingPreferences,
        'preferredLanguageHints': preferredLanguageHints,
        'codeSwitchEnglish': codeSwitchEnglish,
        'indianEnglishAccent': indianEnglishAccent,
        'customKeyterms': customKeyterms,
        if (settingsUpdatedAt != null)
          'settingsUpdatedAt': settingsUpdatedAt!.toUtc().toIso8601String(),
        if (includeSettingsToggles) ...{
          'autoPunctuation': autoPunctuation,
          'autoCapitalization': autoCapitalization,
          'historyEnabled': historyEnabled,
          'hapticFeedback': hapticFeedback,
          'floatingEnabled': floatingEnabled,
        },
      };

  LanguagePreferencesState copyWith({
    String? recognitionMode,
    String? preferredLanguage,
    bool clearPreferredLanguage = false,
    String? lastFixedLanguage,
    String? writingStyle,
    String? autoWritingStyle,
    Map<String, String>? perLanguageWritingPreferences,
    List<String>? preferredLanguageHints,
    bool? autoPunctuation,
    bool? autoCapitalization,
    bool? codeSwitchEnglish,
    bool? indianEnglishAccent,
    List<String>? customKeyterms,
    bool? historyEnabled,
    bool? hapticFeedback,
    bool? floatingEnabled,
    DateTime? settingsUpdatedAt,
    bool? hasPendingCloudSync,
    SpeechSyncStatus? syncStatus,
    String? syncMessage,
    bool clearSyncMessage = false,
  }) {
    return LanguagePreferencesState(
      recognitionMode: recognitionMode ?? this.recognitionMode,
      preferredLanguage: clearPreferredLanguage
          ? null
          : (preferredLanguage ?? this.preferredLanguage),
      lastFixedLanguage: lastFixedLanguage ?? this.lastFixedLanguage,
      writingStyle: writingStyle ?? this.writingStyle,
      autoWritingStyle: autoWritingStyle ?? this.autoWritingStyle,
      perLanguageWritingPreferences:
          perLanguageWritingPreferences ?? this.perLanguageWritingPreferences,
      preferredLanguageHints:
          preferredLanguageHints ?? this.preferredLanguageHints,
      autoPunctuation: autoPunctuation ?? this.autoPunctuation,
      autoCapitalization: autoCapitalization ?? this.autoCapitalization,
      codeSwitchEnglish: codeSwitchEnglish ?? this.codeSwitchEnglish,
      indianEnglishAccent: indianEnglishAccent ?? this.indianEnglishAccent,
      customKeyterms: customKeyterms ?? this.customKeyterms,
      historyEnabled: historyEnabled ?? this.historyEnabled,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      floatingEnabled: floatingEnabled ?? this.floatingEnabled,
      settingsUpdatedAt: settingsUpdatedAt ?? this.settingsUpdatedAt,
      hasPendingCloudSync: hasPendingCloudSync ?? this.hasPendingCloudSync,
      syncStatus: syncStatus ?? this.syncStatus,
      syncMessage: clearSyncMessage ? null : (syncMessage ?? this.syncMessage),
    );
  }
}

class LanguagePreferencesController
    extends StateNotifier<LanguagePreferencesState> {
  LanguagePreferencesController(
    this._ref,
    this._api,
    this._bridge, {
    bool autoInitialize = true,
  }) : super(LanguagePreferencesState()) {
    _eventSub = _bridge.recordingEvents.listen((event) {
      if (!mounted) return;
      final type = event['type'];
      if (type == 'overlay_disabled' && state.floatingEnabled) {
        state = state.copyWith(floatingEnabled: false);
      }
    });
    if (autoInitialize) {
      Future.microtask(initialize);
    }
  }

  final Ref _ref;
  final ApiClient _api;
  final NativeBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _eventSub;
  bool _initialized = false;
  bool _hasUsedMultilingual = false;

  Future<void> initialize() async {
    if (_initialized || !mounted) return;
    _initialized = true;
    await loadLocalPreferences();
    if (!mounted) return;
    if (_ref.read(authControllerProvider).status == AuthStatus.authenticated) {
      await loadFromServer();
    } else if (state.syncStatus == SpeechSyncStatus.loading) {
      state = state.copyWith(syncStatus: SpeechSyncStatus.idle);
    }
  }

  Future<void> loadLocalPreferences() async {
    if (!mounted) return;
    state = state.copyWith(
      syncStatus: SpeechSyncStatus.loading,
      clearSyncMessage: true,
    );
    try {
      final initial = state.settingsUpdatedAt;
      final raw = await _bridge.loadSpeechPreferences();
      if (!mounted || state.settingsUpdatedAt != initial) return;
      if (raw == null || raw.isEmpty) {
        state = state.copyWith(syncStatus: SpeechSyncStatus.idle);
        return;
      }
      _applyRawPreferences(raw, fromCloud: false);
      if (raw['recognitionMode'] != 'auto' ||
          raw['preferredLanguageHints'] is! List ||
          !(raw['preferredLanguageHints'] as List).contains('en')) {
        await _persistLocally();
      }
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(syncStatus: SpeechSyncStatus.idle);
    }
  }

  Future<void> loadFromServer() async {
    if (!mounted) return;
    if (_ref.read(authControllerProvider).status != AuthStatus.authenticated) {
      return;
    }

    // If offline edits happened earlier, try pushing those first instead of
    // clobbering newer user selections with stale server state.
    if (state.hasPendingCloudSync) {
      await retryCloudSync();
      return;
    }

    try {
      final initial = state.settingsUpdatedAt;
      final data = await _api.get('/api/preferences');
      if (!mounted || state.settingsUpdatedAt != initial) return;
      final prefs = data['preferences'] as Map<String, dynamic>?;
      if (prefs != null) {
        final serverUpdated = _parseDateTime(prefs['settingsUpdatedAt']);
        final localUpdated = state.settingsUpdatedAt;
        if (localUpdated != null &&
            serverUpdated != null &&
            localUpdated.isAfter(serverUpdated)) {
          await retryCloudSync();
          return;
        }
        _applyRawPreferences(prefs, fromCloud: true);
        await _persistLocally();
      }
    } on AppException catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        syncStatus: _classifyError(e),
        syncMessage: e.message,
      );
    } catch (_) {
      // Retain local persistent preferences when offline
    }
  }

  void applyServerPreferencesPayload(Map<String, dynamic> raw) {
    _applyRawPreferences(raw, fromCloud: true);
    unawaited(_persistLocally());
  }

  Future<void> selectAutoMode() async {
    final now = DateTime.now().toUtc();
    final seedPrimary = !_hasUsedMultilingual &&
        state.selectedCapability?.supportsNova3MultilingualHint == true;
    _hasUsedMultilingual = true;
    state = state.copyWith(
      recognitionMode: 'auto',
      preferredLanguageHints: seedPrimary &&
              state.preferredLanguageHints.length == 1 &&
              state.preferredLanguageHints.first == 'en' &&
              state.preferredLanguage != null &&
              state.preferredLanguage != 'en'
          ? [if (state.codeSwitchEnglish) 'en', state.preferredLanguage!]
          : state.preferredLanguageHints,
      clearPreferredLanguage: true,
      writingStyle: state.autoWritingStyle,
      settingsUpdatedAt: now,
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> selectFixedLanguage(String code) async {
    final cap = findSpeechLanguage(code);
    if (cap == null || !cap.supportsNova3Fixed) {
      state = state.copyWith(
        syncStatus: SpeechSyncStatus.unsupportedLanguage,
        syncMessage:
            'Language "$code" is not supported cleanly by Nova-3. Please choose one of the listed languages.',
      );
      return;
    }

    final restoredStyle = cap.supportsWritingStyle
        ? (state.perLanguageWritingPreferences[cap.code] ?? 'native')
        : 'native';
    final now = DateTime.now().toUtc();

    state = state.copyWith(
      recognitionMode: 'fixed',
      preferredLanguage: cap.code,
      lastFixedLanguage: cap.code,
      writingStyle: restoredStyle,
      settingsUpdatedAt: now,
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> setLanguage(String code) async {
    if (code == 'multi' || code == 'auto') {
      await selectAutoMode();
    } else {
      await selectFixedLanguage(code);
    }
  }

  Future<void> setMultilingualMode(bool enabled) async {
    if (enabled) {
      await selectAutoMode();
    } else {
      final primary = state.preferredLanguageHints.where((c) =>
          c != 'en' && findSpeechLanguage(c)?.supportsNova3Fixed == true);
      final fallback = primary.contains(state.lastFixedLanguage)
          ? state.lastFixedLanguage
          : primary.firstOrNull ??
              (state.preferredLanguageHints.contains('en')
                  ? 'en'
                  : state.lastFixedLanguage);
      await selectFixedLanguage(fallback);
    }
  }

  Future<void> toggleSelectedLanguage(String code) async {
    final cap = findSpeechLanguage(code);
    if (cap == null) return;

    if (!state.isAutoMode) {
      await selectFixedLanguage(cap.code);
      return;
    }

    await toggleLanguageHint(cap.code);
  }

  Future<void> setLanguageWritingStyle(String code, String style) async {
    if (style != 'native' && style != 'romanized') return;
    final cap = findSpeechLanguage(code);
    if (cap == null || !cap.supportsWritingStyle) return;

    final updatedPerLang = Map<String, String>.from(
      state.perLanguageWritingPreferences,
    )..[cap.code] = style;

    final now = DateTime.now().toUtc();
    final isFixedThisLang =
        state.isFixedMode && state.preferredLanguage == cap.code;

    state = state.copyWith(
      writingStyle: isFixedThisLang ? style : state.writingStyle,
      perLanguageWritingPreferences: updatedPerLang,
      settingsUpdatedAt: now,
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> setWritingStyle(String style) async {
    if (style != 'native' && style != 'romanized') return;
    final now = DateTime.now().toUtc();

    if (state.isFixedMode) {
      final cap = findSpeechLanguage(state.preferredLanguage);
      if (cap == null || !cap.supportsWritingStyle) {
        return;
      }
      final updatedPerLang = Map<String, String>.from(
        state.perLanguageWritingPreferences,
      )..[cap.code] = style;

      state = state.copyWith(
        writingStyle: style,
        perLanguageWritingPreferences: updatedPerLang,
        settingsUpdatedAt: now,
        hasPendingCloudSync: true,
        syncStatus: SpeechSyncStatus.saving,
        clearSyncMessage: true,
      );
    } else {
      state = state.copyWith(
        writingStyle: style,
        autoWritingStyle: style,
        settingsUpdatedAt: now,
        hasPendingCloudSync: true,
        syncStatus: SpeechSyncStatus.saving,
        clearSyncMessage: true,
      );
    }

    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> toggleLanguageHint(String code) async {
    if (code == 'en') return;
    final cap = findSpeechLanguage(code);
    if (cap == null) {
      state = state.copyWith(
        syncStatus: SpeechSyncStatus.unsupportedLanguage,
        syncMessage: 'Unsupported language hint "$code".',
      );
      return;
    }

    if (!cap.supportsNova3MultilingualHint &&
        !state.preferredLanguageHints.contains(cap.code)) {
      state = state.copyWith(
        syncStatus: SpeechSyncStatus.unsupportedLanguage,
        syncMessage: cap.multilingualLimitationNote ??
            '${cap.englishName} cannot be used as a Nova-3 multilingual hint. Select ${cap.englishName} directly to use Nova-3 monolingual mode.',
      );
      return;
    }

    final current = List<String>.from(state.preferredLanguageHints);
    if (current.contains(cap.code)) {
      current.remove(cap.code);
    } else {
      current.add(cap.code);
    }

    state = state.copyWith(
      preferredLanguageHints: current,
      codeSwitchEnglish: current.contains('en'),
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> clearLanguageHints() async {
    if (state.preferredLanguageHints.isEmpty) return;
    state = state.copyWith(
      preferredLanguageHints: const [],
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer(state.toPayload());
  }

  Future<void> setAutoPunctuation(bool enabled) async {
    state = state.copyWith(
      autoPunctuation: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer({'autoPunctuation': enabled, ..._timestampPatch()});
  }

  Future<void> setAutoCapitalization(bool enabled) async {
    state = state.copyWith(
      autoCapitalization: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer({'autoCapitalization': enabled, ..._timestampPatch()});
  }

  Future<void> setHistoryEnabled(bool enabled) async {
    state = state.copyWith(
      historyEnabled: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer({'historyEnabled': enabled, ..._timestampPatch()});
  }

  Future<void> setHapticFeedback(bool enabled) async {
    state = state.copyWith(
      hapticFeedback: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _persistLocally();
    await _pushToServer({'hapticFeedback': enabled, ..._timestampPatch()});
  }

  Future<void> setFloatingEnabled(bool enabled) async {
    state = state.copyWith(
      floatingEnabled: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      hasPendingCloudSync: true,
    );
    await _persistLocally();
    await _pushToServer({'floatingEnabled': enabled, ..._timestampPatch()});
  }

  Future<void> setCodeSwitchEnglish(bool enabled) async {
    final hints = [...state.preferredLanguageHints];
    final updateSelection = state.isAutoMode;
    if (updateSelection) {
      hints.remove('en');
      if (enabled) hints.add('en');
    }
    state = state.copyWith(
      preferredLanguageHints: hints,
      hasPendingCloudSync: updateSelection || state.hasPendingCloudSync,
      codeSwitchEnglish: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      syncStatus: SpeechSyncStatus.saved,
      syncMessage:
          enabled ? 'English mixing enabled' : 'English mixing disabled',
    );
    await _persistLocally();
    if (updateSelection) await _pushToServer(state.toPayload());
  }

  Future<void> setIndianEnglishAccent(bool enabled) async {
    state = state.copyWith(
      indianEnglishAccent: enabled,
      settingsUpdatedAt: DateTime.now().toUtc(),
      syncStatus: SpeechSyncStatus.saved,
      syncMessage: enabled
          ? 'Indian English (en-IN) tuning enabled'
          : 'Standard English tuning restored',
    );
    await _persistLocally();
  }

  Future<void> addCustomKeyterm(String rawTerm) async {
    final cleaned = sanitizeCustomKeyterms([...state.customKeyterms, rawTerm]);
    if (cleaned.length == state.customKeyterms.length) return;
    state = state.copyWith(
      customKeyterms: cleaned,
      settingsUpdatedAt: DateTime.now().toUtc(),
      syncStatus: SpeechSyncStatus.saved,
      syncMessage: 'Custom vocabulary updated',
    );
    await _persistLocally();
  }

  Future<void> removeCustomKeyterm(String term) async {
    final next = state.customKeyterms
        .where((e) => e.toLowerCase() != term.toLowerCase())
        .toList(growable: false);
    state = state.copyWith(
      customKeyterms: next,
      settingsUpdatedAt: DateTime.now().toUtc(),
      syncStatus: SpeechSyncStatus.saved,
      syncMessage: 'Custom vocabulary updated',
    );
    await _persistLocally();
  }

  Future<void> retryCloudSync() async {
    state = state.copyWith(
      syncStatus: SpeechSyncStatus.saving,
      clearSyncMessage: true,
    );
    await _pushToServer(state.toPayload());
  }

  Map<String, dynamic> _timestampPatch() => {
        if (state.settingsUpdatedAt != null)
          'settingsUpdatedAt':
              state.settingsUpdatedAt!.toUtc().toIso8601String(),
      };

  void _applyRawPreferences(
    Map<String, dynamic> raw, {
    required bool fromCloud,
  }) {
    final rawMode = raw['recognitionMode'] as String?;
    _hasUsedMultilingual = _hasUsedMultilingual ||
        rawMode == 'auto' ||
        raw['hasUsedMultilingual'] == true;
    final rawLang = raw['preferredLanguage'] as String?;
    final cap = findSpeechLanguage(rawLang);
    final resolvedMode = rawMode == 'auto' ? 'auto' : 'fixed';

    final resolvedPreferred =
        resolvedMode == 'fixed' ? (cap?.code ?? state.lastFixedLanguage) : null;

    final perLang = defaultPerLanguageWritingPreferences();
    final rawPerLang = raw['perLanguageWritingPreferences'];
    if (rawPerLang is Map) {
      for (final entry in rawPerLang.entries) {
        final k = entry.key.toString();
        final v = entry.value?.toString();
        if (perLang.containsKey(k) && (v == 'native' || v == 'romanized')) {
          perLang[k] = v!;
        }
      }
    }

    final rawHints = raw['preferredLanguageHints'];
    final hints = rawHints is List
        ? sanitizeSelectedLanguages(rawHints.map((e) => e.toString()).toList())
        : state.preferredLanguageHints;

    final rawStyle = (raw['writingStyle'] as String?) == 'romanized'
        ? 'romanized'
        : 'native';
    final effectiveStyle = resolvedMode == 'fixed' && resolvedPreferred != null
        ? (!(findSpeechLanguage(resolvedPreferred)?.supportsWritingStyle ??
                false)
            ? 'native'
            : (perLang[resolvedPreferred] ?? rawStyle))
        : rawStyle;

    state = state.copyWith(
      recognitionMode: resolvedMode,
      preferredLanguage: resolvedPreferred,
      clearPreferredLanguage: resolvedPreferred == null,
      lastFixedLanguage: resolvedPreferred ??
          findSpeechLanguage(raw['lastFixedLanguage'] as String?)?.code ??
          state.lastFixedLanguage,
      writingStyle: effectiveStyle,
      autoWritingStyle:
          resolvedMode == 'auto' ? effectiveStyle : state.autoWritingStyle,
      perLanguageWritingPreferences: perLang,
      preferredLanguageHints: hints,
      autoPunctuation:
          (raw['autoPunctuation'] as bool?) ?? state.autoPunctuation,
      autoCapitalization:
          (raw['autoCapitalization'] as bool?) ?? state.autoCapitalization,
      codeSwitchEnglish:
          (raw['codeSwitchEnglish'] as bool?) ?? state.codeSwitchEnglish,
      indianEnglishAccent:
          (raw['indianEnglishAccent'] as bool?) ?? state.indianEnglishAccent,
      customKeyterms: raw['customKeyterms'] is List
          ? sanitizeCustomKeyterms(
              (raw['customKeyterms'] as List).map((e) => e.toString()).toList(),
            )
          : state.customKeyterms,
      historyEnabled: (raw['historyEnabled'] as bool?) ?? state.historyEnabled,
      hapticFeedback: (raw['hapticFeedback'] as bool?) ?? state.hapticFeedback,
      floatingEnabled:
          (raw['floatingEnabled'] as bool?) ?? state.floatingEnabled,
      settingsUpdatedAt:
          _parseDateTime(raw['settingsUpdatedAt']) ?? state.settingsUpdatedAt,
      hasPendingCloudSync: !fromCloud && raw['hasPendingCloudSync'] == true,
      syncStatus: SpeechSyncStatus.idle,
      clearSyncMessage: true,
    );
  }

  Future<void> _persistLocally() async {
    await _bridge.saveSpeechPreferences({
      ...state.toPayload(),
      'hasUsedMultilingual': _hasUsedMultilingual,
      'lastFixedLanguage': state.lastFixedLanguage,
      'hasPendingCloudSync': state.hasPendingCloudSync,
    });
    await _bridge.syncNativeState(
      apiBaseUrl: AppConfig.apiBaseUrl,
      preferredLanguage: state.preferredLanguage ?? 'multi',
      autoPunctuation: state.autoPunctuation,
      saveHistory: state.historyEnabled,
      hapticFeedback: state.hapticFeedback,
    );
  }

  Future<void> _pushToServer(Map<String, dynamic> data) async {
    if (!mounted) return;
    if (_ref.read(authControllerProvider).status != AuthStatus.authenticated) {
      state = state.copyWith(
        syncStatus: SpeechSyncStatus.saved,
        hasPendingCloudSync: true,
        syncMessage:
            'Saved on device. Sign in to sync across restarts & cloud.',
      );
      return;
    }

    final revision = state.settingsUpdatedAt;
    bool stale() => !mounted || state.settingsUpdatedAt != revision;
    try {
      final response = await _api.patch('/api/preferences', data: data);
      if (stale()) return;
      final prefs = response['preferences'] as Map<String, dynamic>?;
      if (prefs != null) {
        _applyRawPreferences(prefs, fromCloud: true);
        await _persistLocally();
      }
      if (stale()) return;
      state = state.copyWith(
        hasPendingCloudSync: false,
        syncStatus: SpeechSyncStatus.saved,
        syncMessage: 'Speech preferences saved',
      );
      if (prefs == null) await _persistLocally();
    } on AppException catch (e) {
      if (stale()) return;
      state = state.copyWith(
        hasPendingCloudSync: true,
        syncStatus: _classifyError(e),
        syncMessage: e.message,
      );
    } catch (_) {
      if (stale()) return;
      state = state.copyWith(
        hasPendingCloudSync: true,
        syncStatus: SpeechSyncStatus.offline,
        syncMessage:
            'Saved locally on your phone. Cloud sync will retry when online.',
      );
    }
  }

  SpeechSyncStatus _classifyError(AppException e) {
    if (e.code == 'UNSUPPORTED_LANGUAGE' || e.code == 'INVALID_LANGUAGE_HINT') {
      return SpeechSyncStatus.unsupportedLanguage;
    }
    if (e.statusCode == 401 || e.code == 'UNAUTHORIZED') {
      return SpeechSyncStatus.authError;
    }
    if (e.code == 'NETWORK_ERROR' || e.code == 'TIMEOUT') {
      return SpeechSyncStatus.offline;
    }
    return SpeechSyncStatus.syncError;
  }

  DateTime? _parseDateTime(dynamic raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim())?.toUtc();
    }
    return null;
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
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
