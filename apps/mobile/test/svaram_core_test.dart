import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:svaram/core/errors/app_exception.dart';
import 'package:svaram/core/constants/languages.dart';
import 'package:svaram/core/network/api_client.dart';
import 'package:svaram/core/permissions/permission_state.dart';
import 'package:svaram/core/services/native_bridge.dart';
import 'package:svaram/core/storage/secure_session_storage.dart';
import 'package:svaram/core/theme/svaram_theme.dart';
import 'package:svaram/main.dart' show SvaramApp;
import 'package:svaram/routing/app_router.dart' show appRouterProvider;
import 'package:svaram/features/authentication/auth_controller.dart';
import 'package:svaram/features/authentication/sign_in_screen.dart';
import 'package:svaram/features/history/history_screen.dart';
import 'package:svaram/features/home/home_screen.dart';
import 'package:svaram/features/notifications/notifications_controller.dart';
import 'package:svaram/features/notifications/notifications_screen.dart';
import 'package:svaram/features/onboarding/onboarding_screen.dart';
import 'package:svaram/features/permissions/permissions_screen.dart';
import 'package:svaram/features/recording/dictation_controller.dart';
import 'package:svaram/features/recording/recording_screen.dart';
import 'package:svaram/features/transcription/transcription_result_screen.dart';
import 'package:svaram/features/settings/settings_screen.dart';
import 'package:svaram/features/snippets/new_note_screen.dart';
import 'package:svaram/features/snippets/snippets_screen.dart';
import 'package:svaram/features/subscription/billing_controller.dart';
import 'package:svaram/features/usage/usage_controller.dart';
import 'package:svaram/features/usage/usage_screen.dart';
import 'package:svaram/features/widgets/widget_settings_screen.dart';
import 'package:svaram/shared/widgets/svaram_bottom_nav.dart';
import 'package:svaram/shared/widgets/svaram_loaders.dart';
import 'package:svaram/app/providers.dart';

class _FakeNativeBridge extends NativeBridge {
  _FakeNativeBridge(this.snapshot);

  PermissionSnapshot snapshot;
  bool setupRequired = false;

  @override
  Future<bool> requiresPermissionSetup() async => setupRequired;

  @override
  Future<bool> completePermissionSetup() async {
    if (!snapshot.microphone) {
      return false;
    }
    setupRequired = false;
    return true;
  }

  final StreamController<Map<String, dynamic>> _eventsController =
      StreamController<Map<String, dynamic>>.broadcast();
  String? syncedSessionToken;

  @override
  Stream<Map<String, dynamic>> get recordingEvents => _eventsController.stream;

  void emitEvent(Map<String, dynamic> event) {
    _eventsController.add(event);
  }

  int requestNotificationCalls = 0;
  int requestMicCalls = 0;
  int openOverlaySettingsCalls = 0;
  int openAccessibilitySettingsCalls = 0;
  bool copyBubble = false;
  @override
  Future<bool> isCopyBubble() async => copyBubble;
  @override
  Future<void> setCopyBubble(bool enabled) async {
    copyBubble = enabled;
  }
  int startRecordingCalls = 0;
  int sendTestNotificationCalls = 0;

  @override
  Future<PermissionSnapshot> getPermissions() async => snapshot;

  @override
  Future<PermissionSnapshot> requestMicrophonePermission() async {
    requestMicCalls++;
    return snapshot;
  }

  @override
  Future<PermissionSnapshot> requestNotificationPermission() async {
    requestNotificationCalls++;
    snapshot = PermissionSnapshot(
      microphoneStatus: snapshot.microphoneStatus,
      overlayStatus: snapshot.overlayStatus,
      accessibilityStatus: snapshot.accessibilityStatus,
      notifications: true,
      notificationStatus: NotificationPermissionStatus.granted,
    );
    return snapshot;
  }

  @override
  Future<Map<String, dynamic>> sendTestNotification({
    required String title,
    required String body,
    String? route,
  }) async {
    sendTestNotificationCalls++;
    return {'sent': true, 'granted': snapshot.notifications};
  }

  @override
  Future<void> openOverlaySettings() async {
    openOverlaySettingsCalls++;
  }

  @override
  Future<void> openAccessibilitySettings() async {
    openAccessibilitySettingsCalls++;
  }

  @override
  Future<void> startRecording() async {
    startRecordingCalls++;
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
  }) async {
    if (sessionToken != null) {
      syncedSessionToken = sessionToken;
    }
  }

  @override
  Future<Map<String, dynamic>?> loadSpeechPreferences() async => null;

  @override
  Future<void> saveSpeechPreferences(Map<String, dynamic> payload) async {}

  @override
  Future<bool> isOverlayActive() async => false;

  List<Map<String, dynamic>> storedNotes = const [];
  List<Map<String, String>> syncedPinnedSnippets = const [];

  @override
  Future<List<Map<String, dynamic>>> loadAllNotes() async => storedNotes;

  @override
  Future<void> saveAllNotes(List<Map<String, dynamic>> notes) async {
    storedNotes = List<Map<String, dynamic>>.from(notes);
  }

  @override
  Future<void> syncSnippets(List<Map<String, String>> snippets) async {
    syncedPinnedSnippets = List<Map<String, String>>.from(snippets);
  }
}

class _FakeGoogleAuth extends Fake implements GoogleSignInAuthentication {
  @override
  String? get idToken => null;

  @override
  String? get accessToken => 'fake-android-oauth-access-token';
}

class _FakeGoogleAccount extends Fake implements GoogleSignInAccount {
  @override
  String get email => 'sarathy@example.com';

  @override
  String? get displayName => 'Sarathy';

  @override
  Future<GoogleSignInAuthentication> get authentication async => _FakeGoogleAuth();
}

class _FakeGoogleSignIn extends Fake implements GoogleSignIn {
  _FakeGoogleSignIn({this.pendingSignIn});

  final Completer<GoogleSignInAccount?>? pendingSignIn;

  @override
  Future<GoogleSignInAccount?> signIn() =>
      pendingSignIn != null ? pendingSignIn!.future : Future.value(_FakeGoogleAccount());

  @override
  Future<GoogleSignInAccount?> signOut() async => null;
}

class _InMemorySessionStorage extends SecureSessionStorage {
  StoredSession? stored;

  @override
  Future<void> saveSession(StoredSession session) async {
    stored = session;
  }

  @override
  Future<StoredSession?> readSession() async => stored;

  final Map<String, String> _kv = {};

  @override
  Future<void> saveValue(String key, String value) async {
    _kv[key] = value;
  }

  @override
  Future<String?> readValue(String key) async => _kv[key];

  @override
  Future<void> clearSession() async {
    stored = null;
  }
}

class _FakeInAppPurchase extends Fake implements InAppPurchase {
  @override
  Stream<List<PurchaseDetails>> get purchaseStream =>
      const Stream<List<PurchaseDetails>>.empty();

  @override
  Future<bool> isAvailable() async => false;
}

class _PurchaseStream extends _FakeInAppPurchase {
  final updates = StreamController<List<PurchaseDetails>>.broadcast();
  int acknowledgements = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => updates.stream;

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    acknowledgements++;
  }
}

class _BillingApi extends _FakeApiClient {
  _BillingApi(super.storage);
  bool entitled = false;
  String? lastPath;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? data}) async {
    calls++;
    lastPath = path;
    return {'isEntitled': entitled};
  }
}

class _FakeApiClient extends ApiClient {
  _FakeApiClient(super.storage, {this.shouldFail = false});

  final bool shouldFail;
  final List<Map<String, dynamic>> patchCalls = [];

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/api/notifications') {
      return {
        'unreadCount': 1,
        'notifications': [
          {
            'id': 'notif-1',
            'sourceKey': 'welcome_setup',
            'category': 'setup',
            'title': 'Set up voice everywhere',
            'body': 'Enable microphone, bubble, and keyboard.',
            'actionRoute': '/permissions',
            'isRead': false,
            'createdAt': '2026-12-15T12:00:00Z',
          },
        ],
      };
    }
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    patchCalls.add({'path': path, ...?data});
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
  }) async {
    if (shouldFail) {
      throw Exception('Offline');
    }
    if (path == '/api/auth/google' || path == '/api/auth/dev-session') {
      return {
        'sessionToken': 'verified-jwt-token',
        'expiresAt': '2027-01-01T00:00:00Z',
        'user': {
          'id': 'user-google-1',
          'email': 'sarathy@example.com',
          'displayName': 'Sarathy',
          'avatarUrl': null,
        },
        'preferences': {
          'preferredLanguage': 'multi',
          'autoPunctuation': true,
          'historyEnabled': true,
          'hapticFeedback': true,
        },
      };
    }
    return <String, dynamic>{};
  }
}

void main() {
  testWidgets('blue header appears on Home and all dark screens', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(Theme(
        data: ThemeData(brightness: brightness),
        child: const SizedBox(),
      ));
      final context = tester.element(find.byType(SizedBox));
      expect(SvaramTheme.screenTopGlowDecoration(context, home: true).gradient,
          isNotNull);
      expect(SvaramTheme.screenTopGlowDecoration(context).gradient,
          brightness == Brightness.dark ? isNotNull : isNull);
    }
  });


  testWidgets('pending and unverified payments are never acknowledged', (tester) async {
    final play = _PurchaseStream();
    final api = _BillingApi(_InMemorySessionStorage());
    final container = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(api),
      billingControllerProvider.overrideWith((ref) => BillingController(ref, iap: play)),
    ]);
    addTearDown(play.updates.close);
    addTearDown(container.dispose);
    container.read(billingControllerProvider);
    await tester.pump();

    void send(PurchaseStatus status) {
      play.updates.add([
        PurchaseDetails(
          productID: 'test_annual',
          verificationData: PurchaseVerificationData(
            localVerificationData: '',
            serverVerificationData: 'test-purchase',
            source: 'google_play',
          ),
          transactionDate: null,
          status: status,
        )..pendingCompletePurchase = true,
      ]);
    }

    send(PurchaseStatus.pending);
    await tester.pump();
    expect(api.calls, 0);
    send(PurchaseStatus.purchased);
    await tester.pump();
    expect(api.calls, 1);
    expect(play.acknowledgements, 0);
    api.entitled = true;
    send(PurchaseStatus.restored);
    await tester.pump();
    expect(api.calls, 2);
    expect(api.lastPath, '/api/subscriptions/verify');
    expect(container.read(billingControllerProvider).errorMessage, isNull);
    expect(play.acknowledgements, 1);
    await tester.pump(Duration.zero); // Flush Riverpod entitlement refresh.
  });

  test('Max grants monthly minutes and the paid recording cap', () {
    final usage = UsageSummaryModel.fromJson({
      'planName': 'Max',
      'remainingSeconds': 12000,
      'plans': [
        {'productId':'test_annual','planName':'Max','billingPeriod':'yearly','monthlyMinutes':200},
        {'productId':'invalid','planName':'Pro','billingPeriod':'yearly','monthlyMinutes':180},
      ],
    });
    expect(usage.isPaid, isTrue);
    expect(usage.recordingLimitSeconds, 10800);
    expect(usage.plans['Max']?.minutes, 200);
    expect(usage.plans.containsKey('Pro'), isFalse);
  });

  test('only confirms current subscription entitlements', () {
    final now = DateTime.utc(2026, 12, 17);
    final result = {
      'subscription': {'status': 'canceled', 'expiresAt': '2026-12-18T00:00:00Z'},
    };
    expect(hasSubscriptionAccess(result, now), isTrue);
    expect(hasSubscriptionAccess(result, now.add(const Duration(days: 1))), isFalse);
    expect(hasSubscriptionAccess({...result, 'isEntitled': false}, now), isFalse);
    expect(hasSubscriptionAccess({}, now), isFalse);
  });

  group('PermissionSnapshot', () {
    test('in-app dictation requires only the microphone', () {
      final partial = PermissionSnapshot.fromMap({
        'microphoneStatus': 'permanently_denied',
        'overlayStatus': 'granted',
        'accessibilityStatus': 'disabled',
        'assistantState': 'HIDDEN',
        'notifications': true,
      });

      expect(partial.microphoneStatus, MicrophonePermissionStatus.permanentlyDenied);
      expect(partial.overlayStatus, OverlayPermissionStatus.granted);
      expect(partial.accessibilityStatus, AccessibilityServiceStatus.disabled);
      expect(partial.isReadyForDictation, isFalse);

      final complete = PermissionSnapshot.fromMap({
        'microphoneStatus': 'granted',
        'overlayStatus': 'granted',
        'accessibilityStatus': 'enabled',
        'assistantState': 'READY',
        'notifications': true,
      });

      expect(complete.isReadyForDictation, isTrue);
      expect(complete.assistantState, 'READY');
    });
  });

  group('PermissionsScreen widget behavior', () {
    testWidgets('shows Accessibility assistant setup without IME keyboard and opens Android Accessibility settings',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.permanentlyDenied,
          overlayStatus: OverlayPermissionStatus.notGranted,
          accessibilityStatus: AccessibilityServiceStatus.disabled,
          notifications: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
          ],
          child: const MaterialApp(home: PermissionsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Set up dictation'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.text('Keyboard activation'), findsNothing);
      expect(find.text('Select Keyboard'), findsNothing);
      expect(find.text('Continue for now'), findsOneWidget);

      expect(find.text('Accessibility assistant'), findsNothing);
      expect(find.textContaining('payment apps'), findsOneWidget);
      final optional = find.text('Automatic insertion (optional)');
      await tester.ensureVisible(optional);
      await tester.tap(optional);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Accessibility assistant'), 200);
      await tester.pumpAndSettle();
      expect(find.text('Accessibility assistant'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Your existing keyboard stays unchanged. Select "Swaram Input Assistant" in Accessibility settings.'),
        200,
      );
      await tester.pumpAndSettle();
      final enableButtons = find.widgetWithText(FilledButton, 'Enable');
      await tester.tap(enableButtons.last);
      await tester.pumpAndSettle();
      expect(fakeBridge.openAccessibilitySettingsCalls, 0);
      await tester.tap(find.text('Agree and continue'));
      await tester.pumpAndSettle();
      expect(fakeBridge.openAccessibilitySettingsCalls, 1);
    });

    testWidgets('initial setup needs only the microphone, without overlay or accessibility',
        (tester) async {
      final bridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.denied,
          overlayStatus: OverlayPermissionStatus.notGranted,
          notifications: false,
        ),
      )..setupRequired = true;
      final router = GoRouter(
        initialLocation: '/setup-permissions',
        routes: [
          GoRoute(
            path: '/setup-permissions',
            builder: (_, __) => const PermissionsScreen(requiredSetup: true),
          ),
          GoRoute(
            path: '/home',
            builder: (_, __) => const Scaffold(body: Text('Home reached')),
          ),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [nativeBridgeProvider.overrideWithValue(bridge)],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();

      final continueButton = find.widgetWithText(FilledButton, 'Continue');
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
      expect(find.text('Automatic insertion (optional)'), findsOneWidget);

      bridge.snapshot = const PermissionSnapshot(
        microphoneStatus: MicrophonePermissionStatus.granted,
        overlayStatus: OverlayPermissionStatus.notGranted,
        notifications: false,
      );
      bridge.emitEvent({
        'type': 'permissions_changed',
        'microphone': true,
        'overlay': false,
        'accessibility': false,
      });
      await tester.pumpAndSettle();
      await tester.tap(continueButton);
      await tester.pumpAndSettle();
      expect(find.text('Home reached'), findsOneWidget);
      expect(bridge.setupRequired, isFalse);
      expect(bridge.requestNotificationCalls, 0);
    });

    testWidgets('microphone alone completes optional permissions and navigates home',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.granted,
          overlayStatus: OverlayPermissionStatus.notGranted,
          accessibilityStatus: AccessibilityServiceStatus.disabled,
          notifications: true,
        ),
      );

      final router = GoRouter(
        initialLocation: '/permissions',
        routes: [
          GoRoute(
            path: '/permissions',
            builder: (_, __) => const PermissionsScreen(),
          ),
          GoRoute(
            path: '/home',
            builder: (_, __) => const HomeScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ready to dictate'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text("In-app dictation is ready."),
        200,
      );
      expect(find.text("In-app dictation is ready."), findsOneWidget);

      expect(fakeBridge.openAccessibilitySettingsCalls, 0);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Start recording'), findsOneWidget);
    });
  });

  group('SnippetsScreen (Notes)', () {
    testWidgets('starts empty with no testing data and syncs persisted notes and pin toggles',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('empty_notes_scope'),
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
          ],
          child: const MaterialApp(home: SnippetsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, 'Notes'), findsOneWidget);
      expect(find.text('Quick replies'), findsOneWidget);
      expect(find.text('0 pinned snippets active in floating bubble'), findsOneWidget);
      expect(find.text('No notes saved yet'), findsOneWidget);
      expect(find.text('Meeting link'), findsNothing);
      expect(find.text('Home delivery address'), findsNothing);
      expect(find.byType(SvaramBottomNav), findsOneWidget);
      expect(
        SvaramNavTab.values.map((t) => t.label).toList(),
        ['Home', 'Usage', 'Notes', 'Settings'],
      );
      expect(find.byIcon(Icons.history_rounded), findsNothing);
      expect(find.text('History'), findsNothing);

      // Hydrate with user-saved notes (one Work, one Personal) and verify pin sync + filtering.
      fakeBridge.storedNotes = [
        {
          'id': 'u-1',
          'title': 'Office link',
          'body': 'Join room A',
          'category': 'Work',
          'pinned': true,
        },
        {
          'id': 'u-2',
          'title': 'Gate code',
          'body': '#4812',
          'category': 'Personal',
          'pinned': true,
        },
      ];
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('hydrated_notes_scope'),
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
          ],
          child: const MaterialApp(home: SnippetsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 pinned snippets active in floating bubble'), findsOneWidget);
      expect(find.text('Office link'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Personal'));
      await tester.pumpAndSettle();
      expect(find.text('Gate code'), findsOneWidget);
      expect(find.text('Office link'), findsNothing);

      // Unpin Gate code and verify syncedPinnedSnippets updates to only Office link.
      await tester.tap(find.byTooltip('Unpin snippet').last);
      await tester.pumpAndSettle();
      expect(fakeBridge.syncedPinnedSnippets.map((e) => e['title']).toList(), ['Office link']);
    });

    testWidgets('opens dedicated NewNoteScreen from + New without AlertDialog and syncs saved note',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final router = GoRouter(
        initialLocation: '/notes',
        routes: [
          GoRoute(path: '/notes', builder: (_, __) => const SnippetsScreen()),
          GoRoute(path: '/notes/new', builder: (_, __) => const NewNoteScreen()),
          GoRoute(path: '/home', builder: (_, __) => const SizedBox()),
          GoRoute(path: '/usage', builder: (_, __) => const SizedBox()),
          GoRoute(path: '/settings', builder: (_, __) => const SizedBox()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
          ],
          child: MaterialApp.router(
            theme: SvaramTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('notes_new_button')));
      await tester.pumpAndSettle();

      expect(find.byType(NewNoteScreen), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('New Note'), findsOneWidget);

      await tester.tap(find.byKey(const Key('new_note_save_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Please enter both a title and a description.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('new_note_title_field')),
        'Project update',
      );
      await tester.enterText(
        find.byKey(const Key('new_note_description_field')),
        'Send the updated pricing deck before tomorrow.',
      );
      await tester.tap(find.byKey(const Key('new_note_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Work').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_note_save_button')));
      await tester.pumpAndSettle();

      expect(find.byType(SnippetsScreen), findsOneWidget);
      expect(find.text('Project update'), findsOneWidget);
      expect(
        fakeBridge.syncedPinnedSnippets.map((e) => e['title']).toList(),
        ['Project update'],
      );
      expect(fakeBridge.storedNotes.length, 1);
    });
  });

  group('Switch theme consistency across light and dark modes', () {
    test('SvaramTheme uses black switches in light mode', () {
      final lightTheme = SvaramTheme.light();

      expect(
        lightTheme.switchTheme.trackColor?.resolve({WidgetState.selected}),
        SvaramTheme.textPrimary,
      );
      expect(
        lightTheme.switchTheme.thumbColor?.resolve({WidgetState.selected}),
        Colors.white,
      );
    });

    testWidgets('Settings keeps long account details and controls accessible at large text sizes',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final storage = _InMemorySessionStorage();
      const email = 'asha.devika.subramaniam@example.com';
      await storage.saveSession(const StoredSession(
        token: 'preview',
        expiresAt: '2099-01-01T00:00:00Z',
        userId: 'sample',
        displayName: 'Asha Devika Subramaniam',
        email: email,
      ));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          nativeBridgeProvider.overrideWithValue(
            _FakeNativeBridge(const PermissionSnapshot.empty()),
          ),
          sessionStorageProvider.overrideWithValue(storage),
          apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
          usageSummaryProvider.overrideWith(
            (ref) async => const UsageSummaryModel.freeDefaults(),
          ),
        ],
        child: MaterialApp(
          theme: SvaramTheme.light(),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.6),
            ),
            child: SettingsScreen(),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text(email), findsOneWidget);
      for (final title in ['Automatic punctuation', 'Accessibility assistant', 'Delete account']) {
        await tester.scrollUntilVisible(find.text(title), 180);
        await tester.pumpAndSettle();
        expect(find.text(title).hitTestable(), findsOneWidget);
      }
    });

    testWidgets('copy bubble uses overlay only and can be turned off', (tester) async {
      final bridge = _FakeNativeBridge(const PermissionSnapshot(
        microphoneStatus: MicrophonePermissionStatus.granted,
        overlayStatus: OverlayPermissionStatus.notGranted,
        notifications: false,
      ));
      final storage = _InMemorySessionStorage();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          sessionStorageProvider.overrideWithValue(storage),
          apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
          usageSummaryProvider.overrideWith((_) async => const UsageSummaryModel.freeDefaults()),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const Key('copy_bubble'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(bridge.openOverlaySettingsCalls, 1);
      expect(bridge.copyBubble, isFalse);
      bridge.snapshot = const PermissionSnapshot(
        microphoneStatus: MicrophonePermissionStatus.granted,
        overlayStatus: OverlayPermissionStatus.granted,
        notifications: false,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(bridge.copyBubble, isTrue);
      expect(find.text('Accessibility assistant'), findsOneWidget);
      expect(bridge.openAccessibilitySettingsCalls, 0);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(bridge.copyBubble, isFalse);
    });

    testWidgets('SettingsScreen switches inherit theme without per-widget color overrides',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            usageSummaryProvider.overrideWith(
              (ref) async => const UsageSummaryModel.freeDefaults(),
            ),
            transcriptHistoryProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp(
            theme: SvaramTheme.light(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches, isNotEmpty);
      for (final sw in switches) {
        expect(sw.activeThumbColor, isNull);
        expect(sw.activeTrackColor, isNull);
        expect(sw.trackColor, isNull);
        expect(sw.thumbColor, isNull);
      }
    });
  });

  group('SettingsScreen & HistoryScreen navigation', () {
    testWidgets('opens Transcript history from Settings and shows Free-tier limit notice',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
          GoRoute(path: '/history', builder: (_, __) => const HistoryScreen()),
          GoRoute(path: '/languages', builder: (_, __) => const SizedBox()),
          GoRoute(path: '/permissions', builder: (_, __) => const SizedBox()),
          GoRoute(path: '/subscription', builder: (_, __) => const SizedBox()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            usageSummaryProvider.overrideWith(
              (ref) async => const UsageSummaryModel.freeDefaults(),
            ),
            transcriptHistoryProvider.overrideWith(
              (ref) async => const [
                TranscriptItem(
                  id: 'tr-1',
                  jobId: 'job-1',
                  transcriptText: 'Testing Free-tier history item',
                  audioDurationSeconds: 12,
                  language: 'en',
                  createdAt: '2026-12-15T09:00:00Z',
                ),
              ],
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Transcript history'), 200);
      await tester.ensureVisible(find.text('Transcript history'));
      await tester.pumpAndSettle();
      expect(find.text('Transcript history'), findsOneWidget);
      expect(find.text('Last 5 transcripts kept on Free plan'), findsOneWidget);

      await tester.tap(find.text('Transcript history'));
      await tester.pumpAndSettle();

      expect(find.byType(HistoryScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Transcript history'), findsOneWidget);
      expect(
        find.text('Free account stores your last 5 transcripts; older ones are permanently deleted.'),
        findsOneWidget,
      );
      expect(find.text('Testing Free-tier history item'), findsOneWidget);
      expect(find.byType(SvaramBottomNav), findsNothing);
    });
  });

  group('SignInScreen Google OAuth flow', () {
    testWidgets('authenticates via Google OAuth and navigates to permissions',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();
      final apiClient = _FakeApiClient(storage);
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, __) => const SignInScreen()),
          GoRoute(
            path: '/permissions',
            builder: (_, __) => const PermissionsScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(apiClient),
            googleSignInProvider.overrideWithValue(_FakeGoogleSignIn()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.byType(PermissionsScreen), findsOneWidget);
      expect(storage.stored?.token, 'verified-jwt-token');
      expect(fakeBridge.syncedSessionToken, 'verified-jwt-token');
    });

    testWidgets('routes directly to home when all 3 setup permissions are already completed',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.granted,
          overlayStatus: OverlayPermissionStatus.granted,
          accessibilityStatus: AccessibilityServiceStatus.enabled,
          notifications: true,
        ),
      );
      final storage = _InMemorySessionStorage();
      final apiClient = _FakeApiClient(storage);
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, __) => const SignInScreen()),
          GoRoute(path: '/permissions', builder: (_, __) => const PermissionsScreen()),
          GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(apiClient),
            googleSignInProvider.overrideWithValue(_FakeGoogleSignIn()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(PermissionsScreen), findsNothing);
    });
  });

  group('UsageSummaryModel', () {
    test('computes progress ratio safely', () {
      final model = UsageSummaryModel.fromJson({
        'planName': 'Free',
        'productId': 'svaram_free',
        'subscriptionStatus': 'free',
        'monthlyAllowanceMinutes': 15,
        'allocatedSeconds': 900,
        'consumedSeconds': 450,
        'remainingSeconds': 450,
        'usedMinutes': 7,
        'remainingMinutes': 7,
        'periodStart': '2026-12-01T00:00:00Z',
        'periodEnd': '2027-01-01T00:00:00Z',
      });

      expect(model.progressRatio, closeTo(0.5, 0.001));
      expect(model.remainingMinutes, 7);
    });

    testWidgets('UsageScreen shows balance card and plans without usage history',
        (tester) async {
      final storage = _InMemorySessionStorage();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            billingControllerProvider.overrideWith(
              (ref) => BillingController(ref, iap: _FakeInAppPurchase()),
            ),
            usageSummaryProvider.overrideWith(
              (ref) async => const UsageSummaryModel.freeDefaults(),
            ),
          ],
          child: const MaterialApp(home: UsageScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Remaining balance'), findsOneWidget);
      expect(find.text('Usage history'), findsNothing);
      expect(find.text('No dictation minutes charged yet this cycle.'), findsNothing);
      expect(find.text('Say more. Type less.'), findsOneWidget);
      final headline = tester.widget<Text>(find.text('Say more. Type less.'));
      expect(headline.maxLines, 1);
      expect(headline.softWrap, isFalse);
      expect(find.text('Total Words'), findsOneWidget);
      expect(find.text('Pro'), findsOneWidget);
      expect(find.text('180 Minutes/month'), findsOneWidget);
      expect(find.text('Full saved transcript history'), findsWidgets);
      expect(find.text('Pro unavailable'), findsOneWidget);
      expect(find.textContaining(r'$19.99'), findsNothing);
      expect(find.textContaining(r'$34.99'), findsNothing);
      await tester.scrollUntilVisible(find.text('Max unavailable'), 200);
      final max = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Max unavailable'));
      expect(max.onPressed, isNull);
      expect(find.text('200 Minutes/month'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Restore purchases'), 200);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('15 Minutes/month · 2-min recording limit'), findsOneWidget);
      expect(find.text('Restore purchases'), findsOneWidget);
    });
  });

  group('Home and notifications flow', () {
    testWidgets('HomeScreen renders exact Figma card elements without clutter or a theme toggle', (tester) async {
      final storage = _InMemorySessionStorage();
      final bridge = _FakeNativeBridge(const PermissionSnapshot(
        microphoneStatus: MicrophonePermissionStatus.granted,
        overlayStatus: OverlayPermissionStatus.granted,
        accessibilityStatus: AccessibilityServiceStatus.enabled,
        notifications: true,
      ));
      final api = _FakeApiClient(storage);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(api),
            nativeBridgeProvider.overrideWithValue(bridge),
            usageSummaryProvider.overrideWith(
              (ref) async => UsageSummaryModel.fromJson({
                'planName': 'Free',
                'productId': 'svaram_free',
                'subscriptionStatus': 'free',
                'monthlyAllowanceMinutes': 15,
                'allocatedSeconds': 900,
                'consumedSeconds': 120,
                'remainingSeconds': 780,
                'usedMinutes': 2,
                'remainingMinutes': 13,
                'weeklyTotalMinutes': 42,
                'weeklyActivity': [
                  {'dayLabel': 'M', 'date': '2026-12-14', 'seconds': 240, 'minutes': 4, 'isToday': false},
                  {'dayLabel': 'T', 'date': '2026-12-15', 'seconds': 480, 'minutes': 8, 'isToday': true},
                  {'dayLabel': 'W', 'date': '2026-12-16', 'seconds': 180, 'minutes': 3, 'isToday': false},
                  {'dayLabel': 'T', 'date': '2026-12-17', 'seconds': 900, 'minutes': 15, 'isToday': false},
                  {'dayLabel': 'F', 'date': '2026-12-18', 'seconds': 420, 'minutes': 7, 'isToday': false},
                  {'dayLabel': 'S', 'date': '2026-12-19', 'seconds': 120, 'minutes': 2, 'isToday': false},
                  {'dayLabel': 'S', 'date': '2026-12-20', 'seconds': 180, 'minutes': 3, 'isToday': false},
                ],
              }),
            ),
          ],
          child: MaterialApp(
            theme: SvaramTheme.light(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Exact Figma elements present
      expect(find.text('Swaram.', findRichText: true), findsOneWidget);
      expect(find.image(const AssetImage('assets/images/swaram_logo.png')),
          findsOneWidget);
      expect(find.text('Svaram.'), findsNothing);
      expect(find.text('Start recording'), findsOneWidget);
      expect(find.text('Your voice, everywhere.'), findsNothing);
      expect(find.text('Tap to dictate anything.'), findsOneWidget);
      expect(find.text('Weekly activity'), findsOneWidget);
      expect(find.text('Minutes dictated per day'), findsOneWidget);
      expect(find.text('42 min total'), findsOneWidget);
      expect(find.byKey(const Key('home_notifications_button')), findsOneWidget);
      expect(find.byKey(const Key('home_theme_toggle_button')), findsNothing);

      final monday = find.byKey(const ValueKey('home_day_0'));
      await tester.ensureVisible(monday);
      await tester.pumpAndSettle();
      await tester.tap(monday);
      await tester.pumpAndSettle();
      expect(find.text('4 min'), findsOneWidget);
      await tester.tap(monday);
      await tester.pumpAndSettle();
      expect(find.text('42 min total'), findsOneWidget);

      // Removed legacy KPI/banner cards must stay absent
      expect(find.text('Time saved'), findsNothing);
      expect(find.text('Words dictated'), findsNothing);
      expect(find.text('Voice accuracy'), findsNothing);
      expect(find.text('Complete device permissions setup'), findsNothing);
    });

    testWidgets('Home Start recording requests mic permission on the spot when denied',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.denied,
          overlayStatus: OverlayPermissionStatus.notGranted,
          notifications: true,
        ),
      );
      final storage = _InMemorySessionStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            usageSummaryProvider.overrideWith(
              (ref) async => const UsageSummaryModel.freeDefaults(),
            ),
          ],
          child: MaterialApp(
            theme: SvaramTheme.light(),
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home_start_recording_button')));
      await tester.pumpAndSettle();

      expect(fakeBridge.requestMicCalls, 1);
      expect(fakeBridge.startRecordingCalls, 0);
      expect(
        find.text('Microphone permission is required to start speaking.'),
        findsOneWidget,
      );
    });

    testWidgets('Widget shortcut uses the Home recording flow once',
        (tester) async {
      const channel = MethodChannel('com.svaram.app/widget');
      final messenger = tester.binding.defaultBinaryMessenger;
      var pending = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'takeRecordRequest') return null;
        final requested = pending;
        pending = false;
        return requested;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final bridge = _FakeNativeBridge(const PermissionSnapshot(
        microphoneStatus: MicrophonePermissionStatus.granted,
        overlayStatus: OverlayPermissionStatus.notGranted,
        notifications: true,
      ));
      final storage = _InMemorySessionStorage();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          nativeBridgeProvider.overrideWithValue(bridge),
          sessionStorageProvider.overrideWithValue(storage),
          apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
          usageSummaryProvider.overrideWith(
            (_) async => const UsageSummaryModel.freeDefaults(),
          ),
        ],
        child: const MaterialApp(home: HomeScreen(widgetRecordRequest: '1')),
      ));
      await tester.pumpAndSettle();
      expect(bridge.startRecordingCalls, 1);
    });

    testWidgets('Widget settings persist custom colors and show a pin fallback',
        (tester) async {
      const channel = MethodChannel('com.svaram.app/widget');
      final messenger = tester.binding.defaultBinaryMessenger;
      Map<String, Object?>? savedTheme;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getTheme':
            return {'background': 'plum', 'accent': 'sky'};
          case 'setTheme':
            savedTheme = Map<String, Object?>.from(call.arguments as Map);
            return null;
          case 'pin':
            return false;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          usageSummaryProvider.overrideWith(
            (_) async => const UsageSummaryModel.freeDefaults(),
          ),
        ],
        child: const MaterialApp(home: WidgetSettingsScreen()),
      ));
      await tester.pumpAndSettle();
      expect(find.text('15m left of 15m'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Plum'))
          .selected, isTrue);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mint'));
      await tester.pumpAndSettle();
      expect(savedTheme, {'background': 'plum', 'accent': 'mint'});
      final add = find.text('Add to home screen');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.textContaining('Swaram Dictation'), findsOneWidget);
    });

    testWidgets('NotificationsScreen prompts for push permission when off and sends test alert',
        (tester) async {
      final fakeBridge = _FakeNativeBridge(
        const PermissionSnapshot(
          microphoneStatus: MicrophonePermissionStatus.granted,
          overlayStatus: OverlayPermissionStatus.granted,
          notifications: false,
        ),
      );
      final storage = _InMemorySessionStorage();
      final api = _FakeApiClient(storage);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(api),
            notificationsControllerProvider.overrideWith((ref) {
              return NotificationsController(ref, api, storage, autoRefresh: false);
            }),
          ],
          child: MaterialApp(
            theme: SvaramTheme.light(),
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notifications_permission_banner')), findsOneWidget);
      await tester.tap(find.byKey(const Key('allow_push_notifications_button')));
      await tester.pumpAndSettle();

      expect(fakeBridge.requestNotificationCalls, 1);
      expect(find.byKey(const Key('notifications_permission_banner')), findsNothing);

      expect(find.byKey(const Key('send_test_notification_button')), findsNothing);
      expect(fakeBridge.sendTestNotificationCalls, 0);
    });

    testWidgets('NotificationsScreen lists alerts, filters unread, and marks all read', (tester) async {
      final storage = _InMemorySessionStorage();
      final api = _FakeApiClient(storage);
      late NotificationsController controller;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(api),
            notificationsControllerProvider.overrideWith((ref) {
              controller = NotificationsController(
                ref,
                api,
                storage,
                autoRefresh: false,
              );
              controller.seedItems([
                AppNotificationItem(
                  id: 'notif-local-1',
                  sourceKey: 'welcome',
                  category: 'setup',
                  title: 'Set up voice everywhere',
                  body: 'Enable mic and floating bubble.',
                  isRead: false,
                  createdAt: DateTime(2026, 12, 15, 10, 0),
                  isLocalOnly: true,
                ),
                AppNotificationItem(
                  id: 'notif-local-2',
                  sourceKey: 'plan',
                  category: 'plan',
                  title: 'Free plan active',
                  body: '15 minutes monthly allowance.',
                  isRead: true,
                  createdAt: DateTime(2026, 12, 14, 9, 0),
                  isLocalOnly: true,
                ),
              ]);
              return controller;
            }),
          ],
          child: const MaterialApp(home: NotificationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Unread (1)'), findsOneWidget);
      expect(find.text('Set up voice everywhere'), findsOneWidget);
      expect(find.text('Free plan active'), findsOneWidget);

      await tester.tap(find.text('Unread (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Set up voice everywhere'), findsOneWidget);
      expect(find.text('Free plan active'), findsNothing);

      await tester.tap(find.byKey(const Key('mark_all_read_button')));
      await tester.pumpAndSettle();
      expect(find.text('Unread (0)'), findsOneWidget);
      expect(find.text('No unread notifications'), findsOneWidget);
    });
  });

  group('AuthState & StoredSession', () {
    test('round-trips StoredSession JSON', () {
      const session = StoredSession(
        token: 'jwt-token',
        expiresAt: '2026-12-30T00:00:00Z',
        userId: 'u-1',
        email: 'asha@example.com',
        displayName: 'Asha',
      );
      final restored = StoredSession.fromJson(session.toJson());
      expect(restored.userId, 'u-1');
      expect(restored.email, 'asha@example.com');

      const auth = AuthState.authenticated(session);
      expect(auth.isAuthenticated, isTrue);
      expect(const AuthState.testing().isAuthenticated, isTrue);
    });

    test('enterTestingSession falls back to AuthStatus.testing when offline',
        () async {
      final storage = _InMemorySessionStorage();
      final container = ProviderContainer(
        overrides: [
          sessionStorageProvider.overrideWithValue(storage),
          apiClientProvider.overrideWithValue(
            _FakeApiClient(storage, shouldFail: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).enterTestingSession();
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.testing);
      expect(state.isAuthenticated, isTrue);
      expect(storage.stored, isNull);
    });
  });

  group('AppException', () {
    test('maps API error payloads cleanly', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/usage'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/usage'),
          statusCode: 402,
          data: {
            'error': {
              'code': 'INSUFFICIENT_USAGE',
              'message': 'Monthly transcription allowance exhausted',
            },
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final parsed = AppException.fromDio(dioError);
      expect(parsed.code, 'INSUFFICIENT_USAGE');
      expect(parsed.statusCode, 402);
    });

    test('maps Deepgram err_msg payloads cleanly', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: 'https://api.deepgram.com/v1/listen'),
        response: Response(
          requestOptions: RequestOptions(path: 'https://api.deepgram.com/v1/listen'),
          statusCode: 400,
          data: {
            'err_code': 'BAD_REQUEST',
            'err_msg': 'corrupt or unsupported audio data',
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final parsed = AppException.fromDio(dioError);
      expect(parsed.code, 'BAD_REQUEST');
      expect(parsed.message, 'corrupt or unsupported audio data');
    });
  });

  testWidgets('Listening animation settles on pause and resumes without resetting time',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final bridge = _FakeNativeBridge(const PermissionSnapshot.empty());
    final storage = _InMemorySessionStorage();
    final controller = _TestDictationController(fakeBridge: bridge, storage: storage);
    const live = DictationState(
      phase: DictationPhase.recording,
      amplitude: .7,
      durationMs: 8200,
    );
    controller.setTestState(live);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        nativeBridgeProvider.overrideWithValue(bridge),
        sessionStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
        usageSummaryProvider.overrideWith((ref) async => const UsageSummaryModel.freeDefaults()),
        dictationControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(theme: SvaramTheme.light(), home: const RecordingScreen()),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pause'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
    controller.setTestState(live.copyWith(phase: DictationPhase.paused));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('00:08'), findsOneWidget);
    controller.setTestState(live);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:08'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('DictationState & amplitude stability', () {
    test('copyWith updates duration while preserving phase', () {
      const initial = DictationState(phase: DictationPhase.recording, durationMs: 0);
      final updated = initial.copyWith(durationMs: 2500);
      expect(updated.phase, DictationPhase.recording);
      expect(updated.durationMs, 2500);
    });

    test('native amplitude and pause/resume events transition without flickering phases',
        () async {
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();
      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(fakeBridge),
          sessionStorageProvider.overrideWithValue(storage),
          apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
        ],
      );
      addTearDown(container.dispose);

      container.read(dictationControllerProvider);
      fakeBridge.emitEvent({'type': 'started', 'maxDurationSeconds': 120});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(dictationControllerProvider).phase, DictationPhase.recording);

      fakeBridge.emitEvent({'type': 'amplitude', 'amplitude': 0.85});
      fakeBridge.emitEvent({'type': 'duration', 'durationMs': 1500, 'paused': false});
      await Future<void>.delayed(Duration.zero);
      final afterAmp = container.read(dictationControllerProvider);
      expect(afterAmp.phase, DictationPhase.recording);
      expect(afterAmp.waveform.last, 0.85);
      expect(afterAmp.durationMs, 1500);

      fakeBridge.emitEvent({'type': 'paused', 'durationMs': 1500});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(dictationControllerProvider).phase, DictationPhase.paused);

      fakeBridge.emitEvent({'type': 'cancelled'});
      await Future<void>.delayed(Duration.zero);
      expect(container.read(dictationControllerProvider).phase, DictationPhase.idle);
    });
  });

  group('Meaningful Loaders & Transcript Stepper', () {
    testWidgets('SignInScreen displays real-time 3-step loader while signing in',
        (tester) async {
      final completer = Completer<GoogleSignInAccount?>();
      final fakeBridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();
      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, __) => const SignInScreen()),
          GoRoute(
            path: '/permissions',
            builder: (_, __) => const PermissionsScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(fakeBridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            googleSignInProvider.overrideWithValue(
              _FakeGoogleSignIn(pendingSignIn: completer),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();

      expect(find.byKey(const Key('signin_step_loader')), findsOneWidget);
      expect(find.text('Connecting to Google...'), findsOneWidget);
      expect(find.text('Google account'), findsOneWidget);
      expect(find.text('Verifying session'), findsOneWidget);
      expect(find.text('Loading workspace'), findsOneWidget);

      completer.complete(_FakeGoogleAccount());
      await tester.pumpAndSettle();
      expect(find.byType(PermissionsScreen), findsOneWidget);
    });

    for (final outcome in [DictationPhase.completed, DictationPhase.error]) {
      testWidgets('Recording stays blurred until $outcome', (tester) async {
        final bridge = _FakeNativeBridge(const PermissionSnapshot.empty());
        final storage = _InMemorySessionStorage();
        final controller = _TestDictationController(
          fakeBridge: bridge,
          storage: storage,
        )..setTestState(const DictationState(phase: DictationPhase.recording));
        final router = GoRouter(initialLocation: '/recording', routes: [
          GoRoute(path: '/recording', builder: (_, __) => const RecordingScreen()),
          GoRoute(path: '/result', builder: (_, __) => const Text('Result')),
        ]);
        addTearDown(router.dispose);

        await tester.pumpWidget(ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(bridge),
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            usageSummaryProvider.overrideWith((_) async => const UsageSummaryModel.freeDefaults()),
            dictationControllerProvider.overrideWith((_) => controller),
          ],
          child: MaterialApp.router(routerConfig: router),
        ));
        await tester.pump();
        final original = tester.element(find.byType(RecordingScreen));
        expect(find.byType(CircularProgressIndicator), findsNothing);

        for (final step in DictationProcessingStep.values) {
          controller.setTestState(DictationState(
            phase: DictationPhase.processing,
            processingStep: step,
          ));
          await tester.pump();
          expect(tester.element(find.byType(RecordingScreen)), same(original));
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.byWidgetPredicate((w) => w is ImageFiltered && w.enabled), findsOneWidget);
          expect(find.text('Cancel').hitTestable(), findsNothing);
        }
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        controller.setTestState(DictationState(phase: outcome));
        await tester.pumpAndSettle();
        expect(find.text('Result'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      });
    }

    testWidgets('Result can restart recording or go home on system Back',
        (tester) async {
      final bridge = _FakeNativeBridge(const PermissionSnapshot.empty());
      final storage = _InMemorySessionStorage();
      const result = DictationState(
        phase: DictationPhase.completed,
        transcriptText: 'Hello',
      );
      final controller = _TestDictationController(
        fakeBridge: bridge,
        storage: storage,
      )..setTestState(result);
      final router = GoRouter(initialLocation: '/result', routes: [
        GoRoute(
          path: '/result',
          builder: (_, __) => const TranscriptionResultScreen(),
        ),
        GoRoute(path: '/recording', builder: (_, __) => const Text('Recording')),
        GoRoute(path: '/home', builder: (_, __) => const Text('Home')),
      ]);
      addTearDown(router.dispose);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          dictationControllerProvider.overrideWith((_) => controller),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();

      final recordAgain = find.text('Save & Record Again');
      await tester.ensureVisible(recordAgain);
      await tester.tap(recordAgain);
      await tester.pumpAndSettle();
      expect(controller.startCount, 1);
      controller.setTestState(
        const DictationState(phase: DictationPhase.recording),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recording'), findsOneWidget);

      controller.setTestState(result);
      router.go('/result');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(controller.startCount, 1);
    });

    testWidgets('HistoryScreen shows skeleton cards with meaningful loading banner',
        (tester) async {
      final pendingHistory = Completer<List<TranscriptItem>>();
      final storage = _InMemorySessionStorage();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStorageProvider.overrideWithValue(storage),
            apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
            usageSummaryProvider.overrideWith(
              (ref) async => const UsageSummaryModel.freeDefaults(),
            ),
            transcriptHistoryProvider.overrideWith((_) => pendingHistory.future),
          ],
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pump();

      expect(find.byType(SvaramSkeletonList), findsOneWidget);
      expect(find.text('Loading your recent transcripts...'), findsOneWidget);

      pendingHistory.complete(const []);
      await tester.pumpAndSettle();
      expect(find.text('No transcriptions yet.'), findsOneWidget);
    });
  });

  testWidgets('Swaram ignores saved dark mode and platform brightness changes',
      (tester) async {
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearPlatformBrightnessTestValue);
    platform.platformBrightnessTestValue = Brightness.dark;
    final storage = _InMemorySessionStorage();
    await storage.saveValue('theme_mode_v1', 'dark');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SettingsScreen()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appRouterProvider.overrideWithValue(router),
        nativeBridgeProvider.overrideWithValue(
          _FakeNativeBridge(const PermissionSnapshot.empty()),
        ),
        sessionStorageProvider.overrideWithValue(storage),
        apiClientProvider.overrideWithValue(_FakeApiClient(storage)),
        transcriptHistoryProvider.overrideWith((_) async => const []),
      ],
      child: const SvaramApp(),
    ));
    for (final brightness in [Brightness.dark, Brightness.light, Brightness.dark]) {
      platform.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(SettingsScreen));
      expect(Theme.of(context).brightness, Brightness.light);
      expect(SvaramTheme.screenTopGlowDecoration(context).gradient, isNull);
      expect(find.byType(DropdownButton<ThemeMode>), findsNothing);
    }
    expect(await storage.readValue('theme_mode_v1'), 'dark');
  });


  group('Figma onboarding', () {
    testWidgets('preserves the original wave and navigates all four steps', (tester) async {
      final router = GoRouter(routes:[
        GoRoute(path:'/',builder:(_,__)=>const OnboardingScreen()),
        GoRoute(path:'/sign-in',builder:(_,__)=>const Scaffold(body:Text('Sign in destination'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig:router));
      final bar = find.byKey(const Key('speech_bar_3'));
      final height = tester.getSize(bar).height;
      await tester.pump(const Duration(milliseconds:160));
      expect(tester.getSize(bar).height,isNot(closeTo(height,.1)));
      await tester.pump(const Duration(milliseconds:3840));
      expect(tester.getSize(bar).height,closeTo(height,.01));
      for(var i=0;i<4;i++){
        expect(find.byKey(ValueKey('onboarding_title_${i+1}')),findsOneWidget);
        await tester.tap(find.text('Next').hitTestable());
        await tester.pump();
        await tester.pump(const Duration(milliseconds:400));
      }
      expect(find.text('Sign in destination'),findsOneWidget);
    });
    testWidgets('small screen supports back, skip and reduced motion', (tester) async {
      tester.view.physicalSize=const Size(320,550);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(routes:[
        GoRoute(path:'/',builder:(_,__)=>const OnboardingScreen()),
        GoRoute(path:'/sign-in',builder:(_,__)=>const Scaffold(body:Text('Sign in destination'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        routerConfig:router,
        builder:(context,child)=>MediaQuery(data:const MediaQueryData(disableAnimations:true),child:child!),
      ));
      final bar=find.byKey(const Key('speech_bar_3'));
      final height=tester.getSize(bar).height;
      await tester.pump(const Duration(milliseconds:160));
      expect(tester.getSize(bar).height,height);
      await tester.tap(find.text('Next').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('onboarding_title_1')),findsOneWidget);
      expect(tester.takeException(),isNull);
      await tester.tap(find.text('Skip').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Sign in destination'),findsOneWidget);
    });
  });

}

class _TestDictationController extends StateNotifier<DictationState>
    implements DictationController {
  _TestDictationController({
    required NativeBridge fakeBridge,
    required SecureSessionStorage storage,
  }) : super(
          const DictationState(
            phase: DictationPhase.processing,
            processingStep: DictationProcessingStep.preparingAudio,
            durationMs: 3000,
          ),
        );

  void setTestState(DictationState next) => state = next;

  int startCount = 0;

  @override
  Future<void> cancelDictation() async {}

  @override
  Future<void> pauseDictation() async {}

  @override
  void reset() {}

  @override
  Future<void> resumeDictation() async {}

  @override
  Future<void> startDictation() async {
    startCount++;
  }

  @override
  Future<void> stopDictation() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
