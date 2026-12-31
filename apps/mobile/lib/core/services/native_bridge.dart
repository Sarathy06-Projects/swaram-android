import 'dart:async';
import 'package:flutter/services.dart';
import '../permissions/permission_state.dart';

class NativeBridge {
  NativeBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _method = methodChannel ?? const MethodChannel('com.svaram.app/native'),
        _events = eventChannel ??
            const EventChannel('com.svaram.app/recording_events');

  final MethodChannel _method;
  final EventChannel _events;
  StreamController<Map<String, dynamic>>? _sharedEventsController;
  StreamSubscription<dynamic>? _nativeEventSubscription;

  /// Multiplexes the single Android EventChannel sink safely across all Dart
  /// listeners (DictationController, PermissionController, SettingsScreen, etc.)
  /// so disposing a route-scoped listener never cancels the native EventSink.
  Stream<Map<String, dynamic>> get recordingEvents {
    var controller = _sharedEventsController;
    if (controller == null) {
      controller = StreamController<Map<String, dynamic>>.broadcast(sync: true);
      _sharedEventsController = controller;
      _nativeEventSubscription = _events.receiveBroadcastStream().listen(
        (event) {
          final parsed = event is Map
              ? event.map((key, value) => MapEntry(key.toString(), value))
              : <String, dynamic>{};
          if (!controller!.isClosed) {
            controller.add(parsed);
          }
        },
        onError: (Object error, StackTrace stack) {
          // Keep native event stream alive cleanly across transient blips.
        },
      );
    }
    return controller.stream;
  }

  void dispose() {
    _nativeEventSubscription?.cancel();
    _nativeEventSubscription = null;
    _sharedEventsController?.close();
    _sharedEventsController = null;
  }

  Future<bool> requiresPermissionSetup() async {
    try {
      return await _method.invokeMethod<bool>('requiresPermissionSetup') ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> completePermissionSetup() async =>
      await _method.invokeMethod<bool>('completePermissionSetup') ?? false;

  Future<PermissionSnapshot> getPermissions() async {
    final map =
        await _method.invokeMethod<Map<Object?, Object?>>('getPermissions');
    if (map == null) return const PermissionSnapshot.empty();
    return PermissionSnapshot.fromMap(map);
  }

  Future<PermissionSnapshot> requestMicrophonePermission() async {
    final result =
        await _method.invokeMethod<dynamic>('requestMicrophonePermission');
    if (result is Map<Object?, Object?>) {
      return PermissionSnapshot.fromMap(result);
    }
    return getPermissions();
  }

  Future<PermissionSnapshot> requestNotificationPermission() async {
    try {
      final result =
          await _method.invokeMethod<dynamic>('requestNotificationPermission');
      if (result is Map<Object?, Object?>) {
        return PermissionSnapshot.fromMap(result);
      }
      return await getPermissions();
    } on MissingPluginException {
      return const PermissionSnapshot.empty();
    }
  }

  Future<Map<String, dynamic>> sendTestNotification({
    required String title,
    required String body,
    String? route,
  }) async {
    try {
      final raw = await _method.invokeMethod<Map<Object?, Object?>>(
        'sendTestNotification',
        {
          'title': title,
          'body': body,
          if (route != null) 'route': route,
        },
      );
      if (raw == null) return const {'sent': false, 'granted': false};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return const {'sent': false, 'granted': false};
    }
  }

  Future<void> openAppSettings() async {
    await _method.invokeMethod('openAppSettings');
  }

  Future<void> openOverlaySettings() async {
    await _method.invokeMethod('openOverlaySettings');
  }

  Future<void> manageSubscriptions() =>
      _method.invokeMethod<void>('manageSubscriptions');

  Future<bool> disableAccessibilityAssistant() async =>
      await _method.invokeMethod<bool>('disableAccessibilityAssistant') ?? false;

  Future<void> openAccessibilitySettings() async {
    await _method.invokeMethod('openAccessibilitySettings');
  }

  Future<bool> isCopyBubble() async =>
      await _method.invokeMethod<bool>('isCopyBubble') ?? false;

  Future<void> setCopyBubble(bool enabled) =>
      _method.invokeMethod<void>('setCopyBubble', enabled);

  Future<void> showOverlayBubble() async {
    await _method.invokeMethod('showOverlayBubble');
  }

  Future<void> hideOverlayBubble() async {
    await _method.invokeMethod('hideOverlayBubble');
  }

  Future<bool> isOverlayActive() async {
    final active = await _method.invokeMethod<bool>('isOverlayActive');
    return active ?? false;
  }

  Future<void> startRecording() async {
    await _method.invokeMethod('startRecording');
  }

  Future<void> pauseRecording() async {
    await _method.invokeMethod('pauseRecording');
  }

  Future<void> resumeRecording() async {
    await _method.invokeMethod('resumeRecording');
  }

  Future<void> stopRecording() async {
    await _method.invokeMethod('stopRecording');
  }

  Future<void> cancelRecording() async {
    await _method.invokeMethod('cancelRecording');
  }

  Future<void> syncNativeState({
    String? apiBaseUrl,
    String? sessionToken,
    String? preferredLanguage,
    bool? autoPunctuation,
    int? maxRecordingSeconds,
    bool? saveHistory,
    bool? hapticFeedback,
  }) async {
    try {
      await _method.invokeMethod('syncNativeState', {
        if (apiBaseUrl != null) 'apiBaseUrl': apiBaseUrl,
        if (sessionToken != null) 'sessionToken': sessionToken,
        if (preferredLanguage != null) 'preferredLanguage': preferredLanguage,
        if (autoPunctuation != null) 'autoPunctuation': autoPunctuation,
        if (maxRecordingSeconds != null)
          'maxRecordingSeconds': maxRecordingSeconds,
        if (saveHistory != null) 'saveHistory': saveHistory,
        if (hapticFeedback != null) 'hapticFeedback': hapticFeedback,
      });
    } on MissingPluginException {
      // No-op in headless unit tests
    }
  }

  Future<void> clearNativeSession() async {
    try {
      await _method.invokeMethod('clearNativeSession');
    } on MissingPluginException {
      // No-op in headless unit tests
    }
  }

  Future<void> syncSnippets(List<Map<String, String>> snippets) async {
    try {
      await _method.invokeMethod('syncSnippets', {'snippets': snippets});
    } on MissingPluginException {
      // No-op in headless unit tests
    }
  }

  Future<List<Map<String, dynamic>>> loadAllNotes() async {
    try {
      final raw = await _method.invokeMethod<List<Object?>>('loadAllNotes');
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map((item) => item.map((k, v) => MapEntry(k.toString(), v)))
          .toList(growable: false);
    } on MissingPluginException {
      return const [];
    }
  }

  Future<void> saveAllNotes(List<Map<String, dynamic>> notes) async {
    try {
      await _method.invokeMethod('saveAllNotes', {'notes': notes});
    } on MissingPluginException {
      // No-op in headless unit tests
    }
  }

  Future<Map<String, dynamic>?> loadSpeechPreferences() async {
    try {
      final raw = await _method.invokeMethod<Map<Object?, Object?>>(
        'loadSpeechPreferences',
      );
      if (raw == null) return null;
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> saveSpeechPreferences(Map<String, dynamic> payload) async {
    try {
      await _method.invokeMethod('saveSpeechPreferences', payload);
    } on MissingPluginException {
      // No-op in headless unit tests
    }
  }
}
