import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/app/providers.dart';
import 'package:svaram/core/constants/languages.dart';
import 'package:svaram/core/errors/app_exception.dart';
import 'package:svaram/core/network/api_client.dart';
import 'package:svaram/core/permissions/permission_state.dart';
import 'package:svaram/core/services/deepgram_upload_service.dart';
import 'package:svaram/core/services/native_bridge.dart';
import 'package:svaram/core/services/output_script_formatter.dart';
import 'package:svaram/core/storage/secure_session_storage.dart';
import 'package:svaram/features/authentication/auth_controller.dart';
import 'package:svaram/features/languages/languages_controller.dart';
import 'package:svaram/features/languages/languages_screen.dart';
import 'package:svaram/features/recording/dictation_controller.dart';

class _MemoryNativeBridge extends NativeBridge {
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast();

  Map<String, dynamic>? savedSpeechPrefs;
  final List<Map<String, dynamic>> savedCalls = [];

  @override
  Stream<Map<String, dynamic>> get recordingEvents => _events.stream;

  void emit(Map<String, dynamic> event) => _events.add(event);

  @override
  Future<PermissionSnapshot> getPermissions() async =>
      const PermissionSnapshot.empty();

  @override
  Future<Map<String, dynamic>?> loadSpeechPreferences() async => savedSpeechPrefs;

  @override
  Future<void> saveSpeechPreferences(Map<String, dynamic> payload) async {
    savedSpeechPrefs = Map<String, dynamic>.from(payload);
    savedCalls.add(Map<String, dynamic>.from(payload));
  }

  @override
  Future<void> syncNativeState({
    String? apiBaseUrl,
    String? sessionToken,
    String? preferredLanguage,
    bool? autoPunctuation,
    int? maxRecordingSeconds,
    bool? saveHistory,
    bool? hapticFeedback,
  }) async {}

  @override
  Future<void> startRecording() async {
    emit({'type': 'started', 'maxDurationSeconds': 120});
  }
}

class _MemorySessionStorage extends SecureSessionStorage {
  StoredSession? session = const StoredSession(
    token: 'test-session-jwt',
    expiresAt: '2027-01-01T00:00:00Z',
    userId: 'user-1',
    email: 'user@svaram.app',
  );

  @override
  Future<StoredSession?> readSession() async => session;

  @override
  Future<void> saveSession(StoredSession s) async => session = s;

  @override
  Future<void> clearSession() async => session = null;
}

class _ConfigurableApiClient extends ApiClient {
  _ConfigurableApiClient(super.storage);

  bool failNetwork = false;
  Map<String, dynamic>? serverPrefs;
  final List<Map<String, dynamic>> patchBodies = [];
  final List<Map<String, dynamic>> authorizeBodies = [];
  final List<Map<String, dynamic>> completeBodies = [];

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (failNetwork) {
      throw const AppException(
        code: 'NETWORK_ERROR',
        message: 'No internet connection.',
      );
    }
    if (path == '/api/preferences') {
      return {
        'preferences': serverPrefs ??
            {
              'recognitionMode': 'fixed',
              'preferredLanguage': 'en',
              'writingStyle': 'native',
              'perLanguageWritingPreferences': defaultPerLanguageWritingPreferences(),
              'preferredLanguageHints': <String>['en'],
              'settingsUpdatedAt': '2026-12-15T00:00:00Z',
            },
      };
    }
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    if (failNetwork) {
      throw const AppException(
        code: 'NETWORK_ERROR',
        message: 'Network unavailable while syncing.',
      );
    }
    if (path == '/api/preferences') {
      final body = Map<String, dynamic>.from(data ?? {});
      patchBodies.add(body);
      serverPrefs = {
        ...?serverPrefs,
        ...body,
      };
      return {'preferences': serverPrefs};
    }
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    if (path == '/api/transcription/authorize') {
      authorizeBodies.add(Map<String, dynamic>.from(data ?? {}));
      return {
        'jobId': 'job-123',
        'uploadUrl': 'https://api.deepgram.com/v1/listen?model=nova-3&language=ta',
        'accessToken': 'ephemeral-dg-token',
      };
    }
    if (path == '/api/transcription/complete') {
      completeBodies.add(Map<String, dynamic>.from(data ?? {}));
      return {
        'chargedSeconds': 4,
        'transcript': {
          'id': 'tr-123',
          'transcriptText': data?['transcriptText'] ?? '',
        },
      };
    }
    return <String, dynamic>{};
  }
}

class _FakeDeepgramUploadService extends DeepgramUploadService {
  _FakeDeepgramUploadService(this.nextResponse);

  DeepgramTranscriptionResponse nextResponse;

  @override
  Future<DeepgramTranscriptionResponse> uploadAndTranscribe({
    required String uploadUrl,
    required String accessToken,
    required String filePath,
  }) async {
    return nextResponse;
  }
}

class _AuthenticatedNotifier extends AuthController {
  _AuthenticatedNotifier({
    required super.apiClient,
    required super.storage,
    required super.bridge,
  }) : super(autoRestore: false) {
    state = const AuthState.authenticated(
      StoredSession(
        token: 'jwt-1',
        expiresAt: '2027-01-01T00:00:00Z',
        userId: 'user-1',
        email: 'user@svaram.app',
        displayName: 'Sarathy',
      ),
    );
  }
}

void main() {
  group('Deepgram language capability registry', () {
    test('selects the benchmarked decoder for single-language auto sessions', () {
      for (final code in ['hi', 'en', 'ta', 'te', 'kn']) {
        final spec = buildDeepgramQuerySpec(
          recognitionMode: 'auto',
          preferredLanguageHints: [code],
        );
        expect(spec['language'], 'multi');
        expect(spec['languageHints'], [code]);
      }
    });

    test('builds unrestricted Nova-3 multilingual query when hints omitted', () {
      final spec = buildDeepgramQuerySpec(recognitionMode: 'auto');
      expect(spec['model'], 'nova-3');
      expect(spec['language'], 'multi');
      expect(spec['languageHints'], isEmpty);
    });

    test('unsupported selections cannot silently change recognition', () {
      expect(() => buildDeepgramQuerySpec(recognitionMode: 'auto',
          preferredLanguageHints: ['ta','ml','en']), throwsA(isA<UnsupportedSpeechLanguageException>()));
    });

    test('uses monolingual ml when Malayalam is chosen as fixed language', () {
      final spec = buildDeepgramQuerySpec(
        recognitionMode: 'fixed',
        preferredLanguage: 'ml',
      );
      expect(spec['model'], 'nova-3');
      expect(spec['language'], 'ml');
    });

    test('never falls back silently to English for unsupported codes', () {
      expect(
        () => buildDeepgramQuerySpec(
          recognitionMode: 'fixed',
          preferredLanguage: 'xx',
        ),
        throwsA(isA<UnsupportedSpeechLanguageException>()),
      );
    });

    test('exposes all 103 Deepgram Nova-3 languages and preserves regional variants', () {
      expect(kSpeechLanguages.length, 103);
      expect(kSpeechLanguages.map((c) => c.code).toSet().length, 103);
      expect(
        kSpeechLanguages.where((c) => c.supportsNova3MultilingualHint).length,
        55,
      );
      expect(
        kSpeechLanguages.where((c) => !c.supportsNova3MultilingualHint).length,
        48,
      );
      expect(kDefaultLanguageHints, ['en']);

      expect(findSpeechLanguage('zh-HK')?.code, 'zh-HK');
      expect(findSpeechLanguage('zh-TW')?.code, 'zh-TW');
      expect(findSpeechLanguage('nl-BE')?.code, 'nl-BE');
      expect(findSpeechLanguage('zh-CN')?.code, 'zh');
      expect(findSpeechLanguage('zh-Hant')?.code, 'zh-TW');
      expect(findSpeechLanguage('en-IN')?.code, 'en');

      expect(() => buildDeepgramQuerySpec(recognitionMode: 'auto',
          preferredLanguageHints: ['ur']), throwsA(isA<UnsupportedSpeechLanguageException>()));
    });
  });

  group('OutputScriptFormatter deterministic transliteration', () {
    test('native mode preserves recognized native scripts untouched', () {
      const tamil = 'நான் வீட்டிற்கு செல்கிறேன்.';
      final out = OutputScriptFormatter.format(
        tamil,
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'ta',
          writingStyle: 'native',
        ),
      );
      expect(out, tamil);
    });

    test('romanizes Tamil, Telugu, Kannada, Malayalam & Hindi preserving English & numbers', () {
      final taOut = OutputScriptFormatter.format(
        'நாளைக்கு meeting 3 PM இருக்கு.',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'ta',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'ta': 'romanized'},
        ),
      );
      expect(taOut, contains('meeting'));
      expect(taOut, contains('3 PM'));
      expect(taOut.endsWith('.'), isTrue);
      expect(RegExp(r'[\u0B80-\u0BFF]').hasMatch(taOut), isFalse);

      final teOut = OutputScriptFormatter.format(
        'రేపు office లో meeting ఉంది.',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'te',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'te': 'romanized'},
        ),
      );
      expect(teOut, contains('office'));
      expect(teOut, contains('meeting'));
      expect(RegExp(r'[\u0C00-\u0C7F]').hasMatch(teOut), isFalse);

      final knOut = OutputScriptFormatter.format(
        'ನಾಳೆ office ನಲ್ಲಿ meeting ಇದೆ.',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'kn',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'kn': 'romanized'},
        ),
      );
      expect(knOut, contains('office'));
      expect(RegExp(r'[\u0C80-\u0CFF]').hasMatch(knOut), isFalse);

      final mlOut = OutputScriptFormatter.format(
        'നാളെ office meeting ഉണ്ട്.',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'ml',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'ml': 'romanized'},
        ),
      );
      expect(mlOut, contains('office'));
      expect(mlOut, contains('meeting'));
      expect(RegExp(r'[\u0D00-\u0D7F]').hasMatch(mlOut), isFalse);

      final hiOut = OutputScriptFormatter.format(
        'कल office में 2 PM meeting है.',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'hi',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'hi': 'romanized'},
        ),
      );
      expect(hiOut, contains('office'));
      expect(hiOut, contains('2 PM'));
      expect(hiOut, contains('meeting'));
      expect(RegExp(r'[\u0900-\u097F]').hasMatch(hiOut), isFalse);
    });

    test('applies Hindi anusvara and Tamil post-nasal/cluster voicing accuracy rules', () {
      final hiOut = OutputScriptFormatter.format(
        'मैं घर में हूँ और यह संभव है',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'hi',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'hi': 'romanized'},
        ),
      );
      expect(hiOut.toLowerCase(), contains('main'));
      expect(hiOut.toLowerCase(), contains('men'));
      expect(hiOut.toLowerCase(), contains('sambhav'));

      final taOut = OutputScriptFormatter.format(
        'இந்த பச்சை தங்கம் ரொம்ப நன்றி',
        const SpeechLanguageSnapshot(
          recognitionMode: 'fixed',
          preferredLanguage: 'ta',
          writingStyle: 'romanized',
          perLanguageWritingPreferences: {'ta': 'romanized'},
        ),
      );
      expect(taOut.toLowerCase(), contains('indha'));
      expect(taOut.toLowerCase(), contains('pachchai'));
      expect(taOut.toLowerCase(), contains('thangam'));
      expect(taOut.toLowerCase(), contains('romba'));
      expect(taOut.toLowerCase(), contains('nandri'));
    });

    test('applies per-language styles independently in Multilingual auto mode', () {
      const mixed = 'நாளைக்கு meeting இருக்கு और मैं office में हूँ तथा తెలుగులో మాట్లాడుతున్నాను.';
      final out = OutputScriptFormatter.format(
        mixed,
        const SpeechLanguageSnapshot(
          recognitionMode: 'auto',
          writingStyle: 'native',
          perLanguageWritingPreferences: {
            'ta': 'romanized',
            'te': 'native',
            'kn': 'native',
            'ml': 'native',
            'hi': 'romanized',
          },
        ),
      );
      expect(RegExp(r'[\u0B80-\u0BFF]').hasMatch(out), isFalse);
      expect(RegExp(r'[\u0900-\u097F]').hasMatch(out), isFalse);
      expect(RegExp(r'[\u0C00-\u0C7F]').hasMatch(out), isTrue);
      expect(out, contains('meeting'));
      expect(out, contains('office'));
    });
  });

  group('LanguagePreferencesController state, persistence & offline recovery', () {
    test('defaults to auto, remembers per-language prefs across switches, and persists across restart', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);

      ProviderContainer makeContainer() => ProviderContainer(
            overrides: [
              nativeBridgeProvider.overrideWithValue(bridge),
              apiClientProvider.overrideWithValue(api),
              sessionStorageProvider.overrideWithValue(storage),
              authControllerProvider.overrideWith(
                (ref) => _AuthenticatedNotifier(
                  apiClient: api,
                  storage: storage,
                  bridge: bridge,
                ),
              ),
              languagePreferencesProvider.overrideWith(
                (ref) => LanguagePreferencesController(
                  ref,
                  api,
                  bridge,
                  autoInitialize: false,
                ),
              ),
            ],
          );

      final c1 = makeContainer();
      addTearDown(c1.dispose);
      final ctrl1 = c1.read(languagePreferencesProvider.notifier);
      await ctrl1.initialize();

      expect(c1.read(languagePreferencesProvider).recognitionMode, 'fixed');
      expect(c1.read(languagePreferencesProvider).preferredLanguage, 'en');

      await ctrl1.selectAutoMode();
      expect(c1.read(languagePreferencesProvider).recognitionMode, 'auto');
      expect(c1.read(languagePreferencesProvider).preferredLanguage, isNull);

      await ctrl1.selectFixedLanguage('ta');
      await ctrl1.setWritingStyle('romanized');
      expect(c1.read(languagePreferencesProvider).writingStyle, 'romanized');
      expect(bridge.savedCalls, isNotEmpty);

      // Switch to Telugu -> defaults to native
      await ctrl1.selectFixedLanguage('te');
      expect(c1.read(languagePreferencesProvider).preferredLanguage, 'te');
      expect(c1.read(languagePreferencesProvider).writingStyle, 'native');
      expect(c1.read(languagePreferencesProvider).showWritingStyleSection, isTrue);

      // Switch to English -> hides Indian writing style section
      await ctrl1.selectFixedLanguage('en');
      expect(c1.read(languagePreferencesProvider).preferredLanguage, 'en');
      expect(c1.read(languagePreferencesProvider).showWritingStyleSection, isFalse);

      // Switch back to Tamil -> restores remembered Romanized preference
      await ctrl1.selectFixedLanguage('ta');
      expect(c1.read(languagePreferencesProvider).writingStyle, 'romanized');

      // Simulated app restart with a fresh container loading from NativeBridge
      final c2 = makeContainer();
      addTearDown(c2.dispose);
      await c2.read(languagePreferencesProvider.notifier).initialize();
      final restored = c2.read(languagePreferencesProvider);
      expect(restored.recognitionMode, 'fixed');
      expect(restored.preferredLanguage, 'ta');
      expect(restored.writingStyle, 'romanized');
      expect(restored.perLanguageWritingPreferences['te'], 'native');
    });

    test('preserves local updates offline and retries cloud sync on recovery', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage)..failNetwork = true;

      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          apiClientProvider.overrideWithValue(api),
          sessionStorageProvider.overrideWithValue(storage),
          authControllerProvider.overrideWith(
            (ref) => _AuthenticatedNotifier(
              apiClient: api,
              storage: storage,
              bridge: bridge,
            ),
          ),
          languagePreferencesProvider.overrideWith(
            (ref) => LanguagePreferencesController(
              ref,
              api,
              bridge,
              autoInitialize: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(languagePreferencesProvider.notifier);
      await ctrl.selectFixedLanguage('kn');
      await ctrl.setWritingStyle('romanized');

      final offlineState = container.read(languagePreferencesProvider);
      expect(offlineState.preferredLanguage, 'kn');
      expect(offlineState.writingStyle, 'romanized');
      expect(offlineState.syncStatus, SpeechSyncStatus.offline);
      expect(offlineState.hasPendingCloudSync, isTrue);
      expect(bridge.savedSpeechPrefs?['preferredLanguage'], 'kn');

      // Recover network and retry sync
      api.failNetwork = false;
      await ctrl.retryCloudSync();
      final synced = container.read(languagePreferencesProvider);
      expect(synced.syncStatus, SpeechSyncStatus.saved);
      expect(synced.hasPendingCloudSync, isFalse);
      expect(api.patchBodies.last['preferredLanguage'], 'kn');
    });

    test('rejects Malayalam hint inside Auto mode with clear compatibility message', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);

      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          apiClientProvider.overrideWithValue(api),
          sessionStorageProvider.overrideWithValue(storage),
          languagePreferencesProvider.overrideWith(
            (ref) => LanguagePreferencesController(
              ref,
              api,
              bridge,
              autoInitialize: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(languagePreferencesProvider.notifier);
      await ctrl.toggleLanguageHint('ml');
      final st = container.read(languagePreferencesProvider);
      expect(st.preferredLanguageHints, ['en']);
      expect(st.syncStatus, SpeechSyncStatus.unsupportedLanguage);
      expect(st.syncMessage, contains('Malayalam'));
    });

    test('persists codeSwitchEnglish, indianEnglishAccent, and deduplicated customKeyterms across restart', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);

      ProviderContainer makeContainer() => ProviderContainer(
            overrides: [
              nativeBridgeProvider.overrideWithValue(bridge),
              apiClientProvider.overrideWithValue(api),
              sessionStorageProvider.overrideWithValue(storage),
              languagePreferencesProvider.overrideWith(
                (ref) => LanguagePreferencesController(
                  ref,
                  api,
                  bridge,
                  autoInitialize: false,
                ),
              ),
            ],
          );

      final c1 = makeContainer();
      addTearDown(c1.dispose);
      final ctrl1 = c1.read(languagePreferencesProvider.notifier);
      await ctrl1.selectAutoMode();
      await ctrl1.toggleSelectedLanguage('ta');
      await ctrl1.toggleSelectedLanguage('te');
      await ctrl1.setCodeSwitchEnglish(false);
      await ctrl1.setLanguageWritingStyle('ta', 'romanized');
      await ctrl1.toggleSelectedLanguage('ml');
      expect(c1.read(languagePreferencesProvider).preferredLanguageHints, ['ta','te']);
      await ctrl1.setMultilingualMode(false);
      await ctrl1.setMultilingualMode(true);
      await ctrl1.setIndianEnglishAccent(true);
      await ctrl1.addCustomKeyterm('  Svaram  ');
      await ctrl1.addCustomKeyterm('svaram');
      await ctrl1.addCustomKeyterm('Indiranagar');

      expect(c1.read(languagePreferencesProvider).customKeyterms, ['Svaram', 'Indiranagar']);

      final c2 = makeContainer();
      addTearDown(c2.dispose);
      await c2.read(languagePreferencesProvider.notifier).initialize();
      final restored = c2.read(languagePreferencesProvider);
      expect(restored.toSnapshot().recognitionLanguages, ['ta','te']);
      expect(restored.isLanguageSelected('en'), isFalse);
      expect(restored.styleForLanguage('ta'), 'romanized');
      expect(restored.codeSwitchEnglish, isFalse);
      expect(restored.indianEnglishAccent, isTrue);
      expect(restored.customKeyterms, ['Svaram', 'Indiranagar']);
    });
  });

  group('Active session stability', () {
    test('keeps active recording locked to start-of-session settings when preferences change mid-recording', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);
      final fakeUpload = _FakeDeepgramUploadService(
        const DeepgramTranscriptionResponse(
          requestId: 'dg-req-1',
          transcript: 'நாளைக்கு meeting இருக்கு.',
          durationSeconds: 3.2,
          detectedLanguage: 'ta',
          detectedLanguages: ['ta'],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          apiClientProvider.overrideWithValue(api),
          sessionStorageProvider.overrideWithValue(storage),
          deepgramUploadServiceProvider.overrideWithValue(fakeUpload),
          authControllerProvider.overrideWith(
            (ref) => _AuthenticatedNotifier(
              apiClient: api,
              storage: storage,
              bridge: bridge,
            ),
          ),
          languagePreferencesProvider.overrideWith(
            (ref) => LanguagePreferencesController(
              ref,
              api,
              bridge,
              autoInitialize: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final langCtrl = container.read(languagePreferencesProvider.notifier);
      await langCtrl.selectFixedLanguage('ta');
      await langCtrl.setWritingStyle('romanized');

      final dictCtrl = container.read(dictationControllerProvider.notifier);
      await dictCtrl.startDictation();
      await Future<void>.delayed(Duration.zero);

      expect(container.read(dictationControllerProvider).phase, DictationPhase.recording);

      // User changes settings while recording is still active
      await langCtrl.selectFixedLanguage('hi');
      await langCtrl.setWritingStyle('native');

      // Stop event arrives after settings changed
      bridge.emit({
        'type': 'stopped',
        'filePath': '${Directory.systemTemp.path}/unused.wav',
        'durationMs': 3200,
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Verify authorize sent locked Tamil session and formatted Tamil text as Romanized
      expect(api.authorizeBodies.last['language'], 'ta');
      expect(api.authorizeBodies.last.containsKey('preferredLanguageHints'), isFalse);
      expect(api.authorizeBodies.last.containsKey('writingStyle'), isFalse);
      final formatted = container.read(dictationControllerProvider).transcriptText ?? '';
      expect(formatted, contains('meeting'));
      expect(RegExp(r'[\u0B80-\u0BFF]').hasMatch(formatted), isFalse);

      // Preference state updated cleanly for the next session
      expect(container.read(languagePreferencesProvider).preferredLanguage, 'hi');
    });
  });

  group('Speech & Language screen UI', () {
    Future<void> pumpLanguages(WidgetTester tester, _MemoryNativeBridge bridge,
        _MemorySessionStorage storage, _ConfigurableApiClient api) async {

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(bridge),
            apiClientProvider.overrideWithValue(api),
            sessionStorageProvider.overrideWithValue(storage),
            authControllerProvider.overrideWith(
              (ref) => _AuthenticatedNotifier(
                apiClient: api,
                storage: storage,
                bridge: bridge,
              ),
            ),
            languagePreferencesProvider.overrideWith(
              (ref) => LanguagePreferencesController(
                ref,
                api,
                bridge,
                autoInitialize: false,
              ),
            ),
          ],
          child: const MaterialApp(home: LanguagesScreen()),
        ),
      );
      await tester.pumpAndSettle();

    }

    testWidgets('language rows align and allow larger text on narrow screens', (tester) async {
      final storage = _MemorySessionStorage();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1000);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpLanguages(tester, _MemoryNativeBridge(), storage, _ConfigurableApiClient(storage));
      final tamil = find.byKey(const Key('lang_row_ta'));
      final telugu = find.byKey(const Key('lang_row_te'));
      final dropdown = find.byKey(const Key('style_dropdown_ta'));
      expect(tester.getTopLeft(tamil).dx, 20);
      expect(tester.getSize(tamil).height, tester.getSize(telugu).height);
      expect(tester.getSize(dropdown).height, greaterThanOrEqualTo(48));
      expect(tester.getTopRight(dropdown).dx, 354);
      tester.view.physicalSize = const Size(320, 900);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(dropdown, 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(dropdown).dy, greaterThan(tester.getBottomLeft(find.text('Tamil')).dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders Languages sections, toggles Multilingual mode, multi-selects, filters search, switches per-language styles & warns during active recording', (tester) async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);

      await pumpLanguages(tester, bridge, storage, api);

      expect(find.text('Languages'), findsOneWidget);
      expect(find.text('Multilingual mode'), findsOneWidget);
      // By default Multilingual mode is disabled and English is selected
      expect(find.text('Single-language mode: Transcribing English only.'), findsOneWidget);
      final initialSwitch = tester.widget<Switch>(find.byKey(const Key('switch_multilingual_mode')));
      expect(initialSwitch.value, isFalse);
      expect(
        find.text(
          'Writing style changes the text after recognition. Romanization is approximate. For single-language models such as Malayalam, turn off multilingual mode.',
        ),
        findsOneWidget,
      );
      expect(find.text('ROMANIZED SUPPORTED LANGUAGE'), findsOneWidget);
      expect(find.text('Tamil'), findsOneWidget);
      expect(find.text('Telugu'), findsOneWidget);
      expect(find.text('Kannada'), findsOneWidget);
      expect(find.text('Malayalam'), findsOneWidget);
      expect(find.text('Hindi'), findsOneWidget);
      // All 5 Romanized languages default to Native
      expect(find.text('Native'), findsNWidgets(5));

      final outerScroll = find.byType(Scrollable).first;

      // Enable Multilingual mode when the user wants multi-language dictation
      await tester.tap(find.byKey(const Key('switch_multilingual_mode')));
      await tester.pumpAndSettle();
      expect(api.patchBodies.last['recognitionMode'], 'auto');

      // Multi-select Tamil alongside default English in Multilingual mode
      await tester.tap(find.byKey(const Key('lang_row_ta')));
      await tester.pumpAndSettle();

      // Switch Tamil dropdown from Native -> Tanglish
      await tester.tap(find.byKey(const Key('style_dropdown_ta')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tanglish').last);
      await tester.pumpAndSettle();
      expect(find.text('Tanglish'), findsOneWidget);
      expect(find.text('Native'), findsNWidgets(4));

      // Scroll down to All Deepgram Supported Languages (including English default, Chinese, Japanese, Spanish, German)
      await tester.scrollUntilVisible(
        find.text('ALL DEEPGRAM SUPPORTED LANGUAGES'),
        250,
        scrollable: outerScroll,
      );
      expect(find.text('ALL DEEPGRAM SUPPORTED LANGUAGES'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const Key('lang_row_en')), 100, scrollable: outerScroll);
      expect(find.text('English'), findsAtLeastNWidgets(1));
      expect(find.text('Chinese (Mandarin, Simplified)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('lang_row_es')),
        200,
        scrollable: outerScroll,
      );
      await tester.ensureVisible(find.byKey(const Key('lang_row_es')));
      await tester.pumpAndSettle();
      expect(find.text('Spanish'), findsOneWidget);

      // Toggle Spanish in addition to default English + Tamil
      await tester.tap(find.byKey(const Key('lang_row_es')));
      await tester.pumpAndSettle();
      expect(api.patchBodies.last['preferredLanguageHints'], ['en', 'ta', 'es']);

      await tester.scrollUntilVisible(
        find.byKey(const Key('lang_row_de')),
        200,
        scrollable: outerScroll,
      );
      expect(find.text('German'), findsOneWidget);

      // Test live search filtering
      await tester.scrollUntilVisible(
        find.byKey(const Key('languages_search_field')),
        -350,
        scrollable: outerScroll,
      );
      await tester.enterText(find.byKey(const Key('languages_search_field')), 'Japanese');
      await tester.pumpAndSettle();
      expect(find.text('Japanese'), findsAtLeastNWidgets(1));
      expect(find.text('Tamil'), findsNothing);
      await tester.enterText(find.byKey(const Key('languages_search_field')), '');
      await tester.pumpAndSettle();

      // Scroll up and disable Multilingual mode -> switches to single language
      await tester.scrollUntilVisible(
        find.byKey(const Key('switch_multilingual_mode')),
        -300,
        scrollable: outerScroll,
      );
      await tester.tap(find.byKey(const Key('switch_multilingual_mode')));
      await tester.pumpAndSettle();
      expect(api.patchBodies.last['recognitionMode'], 'fixed');
      expect(find.textContaining('Single-language mode: Transcribing'), findsOneWidget);

      // Active recording banner appears
      bridge.emit({'type': 'started', 'maxDurationSeconds': 120});
      await tester.pumpAndSettle();
      expect(
        find.text('Recording session active — updated settings apply after this recording ends.'),
        findsOneWidget,
      );

      // Verify Accuracy & vocabulary section expands and supports custom keyterms
      await tester.scrollUntilVisible(
        find.byKey(const Key('accuracy_vocabulary_toggle')),
        300,
        scrollable: outerScroll,
      );
      await tester.tap(find.byKey(const Key('accuracy_vocabulary_toggle')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('keyterm_input_field')),
        200,
        scrollable: outerScroll,
      );
      expect(find.byKey(const Key('switch_indian_english_accent')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('keyterm_input_field')), 'Svaram');
      await tester.tap(find.byKey(const Key('keyterm_add_button')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Svaram'), findsOneWidget);
    });
  });

  group('NativeBridge event multiplexing & overlay close sync', () {
    test('cancelling one recordingEvents listener never cancels the native EventChannel for other listeners', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channelName = 'com.svaram.app/test_events';
      const methodCodec = StandardMethodCodec();
      int listenCount = 0;
      int cancelCount = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(channelName, (ByteData? message) async {
        final call = methodCodec.decodeMethodCall(message);
        if (call.method == 'listen') {
          listenCount++;
          return methodCodec.encodeSuccessEnvelope(null);
        }
        if (call.method == 'cancel') {
          cancelCount++;
          return methodCodec.encodeSuccessEnvelope(null);
        }
        return null;
      });

      final bridge = NativeBridge(eventChannel: const EventChannel(channelName));
      addTearDown(() {
        bridge.dispose();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler(channelName, null);
      });

      final receivedA = <Map<String, dynamic>>[];
      final receivedB = <Map<String, dynamic>>[];

      final subA = bridge.recordingEvents.listen(receivedA.add);
      final subB = bridge.recordingEvents.listen(receivedB.add);
      await Future<void>.delayed(Duration.zero);

      Future<void> dispatchNativeEvent(Map<String, dynamic> payload) async {
        final encoded = methodCodec.encodeSuccessEnvelope(payload);
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(channelName, encoded, (_) {});
      }

      await dispatchNativeEvent({'type': 'started', 'source': 'app'});
      expect(receivedA.length, 1);
      expect(receivedB.length, 1);
      expect(listenCount, 1);

      // Simulates closing SettingsScreen while DictationController stays active.
      await subA.cancel();
      expect(cancelCount, 0);

      await dispatchNativeEvent({'type': 'started', 'source': 'app'});
      expect(receivedB.length, 2);
      await subB.cancel();
    });

    test('overlay_temporarily_hidden preserves floatingEnabled while overlay_disabled disables it', () async {
      final bridge = _MemoryNativeBridge();
      final storage = _MemorySessionStorage();
      final api = _ConfigurableApiClient(storage);

      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          apiClientProvider.overrideWithValue(api),
          sessionStorageProvider.overrideWithValue(storage),
          languagePreferencesProvider.overrideWith(
            (ref) => LanguagePreferencesController(
              ref,
              api,
              bridge,
              autoInitialize: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(languagePreferencesProvider).floatingEnabled, isTrue);

      bridge.emit({'type': 'overlay_temporarily_hidden'});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(languagePreferencesProvider).floatingEnabled, isTrue);

      bridge.emit({'type': 'overlay_disabled'});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(languagePreferencesProvider).floatingEnabled, isFalse);

      container.read(dictationControllerProvider);
      bridge.emit({
        'type': 'native_completed',
        'source': 'overlay',
        'transcriptText': 'Hello',
        'chargedSeconds': 2,
      });
      await Future<void>.delayed(Duration.zero);
      expect(container.read(dictationControllerProvider).phase, DictationPhase.idle);
    });
  });
}
