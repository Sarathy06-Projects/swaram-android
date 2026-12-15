import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/services/native_bridge.dart';

enum PermissionActionType {
  microphone,
  notifications,
  overlay,
  keyboardEnable,
  keyboardSelect,
}

class PermissionControllerState {
  const PermissionControllerState({
    required this.snapshot,
    this.activeAction,
    this.errorMessage,
  });

  const PermissionControllerState.initial()
      : snapshot = const PermissionSnapshot.empty(),
        activeAction = null,
        errorMessage = null;

  final PermissionSnapshot snapshot;
  final PermissionActionType? activeAction;
  final String? errorMessage;

  bool get isBusy => activeAction != null;

  PermissionControllerState copyWith({
    PermissionSnapshot? snapshot,
    PermissionActionType? activeAction,
    bool clearAction = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PermissionControllerState(
      snapshot: snapshot ?? this.snapshot,
      activeAction: clearAction ? null : (activeAction ?? this.activeAction),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PermissionController extends StateNotifier<PermissionControllerState> {
  PermissionController(this._bridge) : super(const PermissionControllerState.initial()) {
    _eventSub = _bridge.recordingEvents.listen((event) {
      if (event['type'] == 'permissions_changed') {
        state = state.copyWith(
          snapshot: PermissionSnapshot.fromMap(event),
          clearAction: true,
        );
      }
    });
  }

  final NativeBridge _bridge;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  Future<void> refresh() async {
    try {
      final latest = await _bridge.getPermissions();
      state = state.copyWith(snapshot: latest, clearError: true);
    } on MissingPluginException {
      // Ignored in pure Dart test environments without platform channels.
    } catch (_) {
      state = state.copyWith(
        errorMessage: 'Unable to read Android permission status.',
      );
    }
  }

  Future<void> requestMicrophone() async {
    if (state.isBusy) return;
    state = state.copyWith(
      activeAction: PermissionActionType.microphone,
      clearError: true,
    );
    try {
      await refresh();
      if (state.snapshot.microphoneStatus ==
          MicrophonePermissionStatus.permanentlyDenied) {
        await _bridge.openAppSettings();
      } else {
        final updated = await _bridge.requestMicrophonePermission();
        state = state.copyWith(snapshot: updated);
      }
    } on PlatformException catch (e) {
      state = state.copyWith(errorMessage: e.message ?? 'Permission request failed.');
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<bool> requestNotifications() async {
    if (state.isBusy) return state.snapshot.notifications;
    state = state.copyWith(
      activeAction: PermissionActionType.notifications,
      clearError: true,
    );
    try {
      await refresh();
      if (state.snapshot.notificationStatus ==
          NotificationPermissionStatus.permanentlyDenied) {
        await _bridge.openAppSettings();
        return false;
      }
      final updated = await _bridge.requestNotificationPermission();
      state = state.copyWith(snapshot: updated);
      return updated.notifications;
    } on PlatformException catch (e) {
      state = state.copyWith(
        errorMessage: e.message ?? 'Notification permission request failed.',
      );
      return false;
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<Map<String, dynamic>> sendTestNotification({
    String title = 'Swaram notifications active',
    String body = 'Push alerts and dictation updates are working on this device.',
    String? route = '/notifications',
  }) async {
    if (state.isBusy) return const {'sent': false, 'granted': false};
    state = state.copyWith(
      activeAction: PermissionActionType.notifications,
      clearError: true,
    );
    try {
      final result = await _bridge.sendTestNotification(
        title: title,
        body: body,
        route: route,
      );
      await refresh();
      return result;
    } on PlatformException catch (e) {
      state = state.copyWith(
        errorMessage: e.message ?? 'Unable to send notification.',
      );
      return const {'sent': false, 'granted': false};
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<void> openAppSettings() async {
    if (state.isBusy) return;
    state = state.copyWith(
      activeAction: PermissionActionType.microphone,
      clearError: true,
    );
    try {
      await _bridge.openAppSettings();
    } on PlatformException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<void> openOverlaySettings() async {
    if (state.isBusy) return;
    state = state.copyWith(
      activeAction: PermissionActionType.overlay,
      clearError: true,
    );
    try {
      await _bridge.openOverlaySettings();
    } on PlatformException catch (e) {
      state = state.copyWith(
        errorMessage: e.message ?? 'Overlay settings are unavailable on this device.',
      );
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<void> openKeyboardSettings() async {
    if (state.isBusy) return;
    state = state.copyWith(
      activeAction: PermissionActionType.keyboardEnable,
      clearError: true,
    );
    try {
      await _bridge.openKeyboardSettings();
    } on PlatformException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<void> showKeyboardPicker() async {
    if (state.isBusy) return;
    state = state.copyWith(
      activeAction: PermissionActionType.keyboardSelect,
      clearError: true,
    );
    try {
      await _bridge.showInputMethodPicker();
    } on PlatformException catch (e) {
      state = state.copyWith(errorMessage: e.message);
    } finally {
      state = state.copyWith(clearAction: true);
    }
  }

  Future<void> showOverlayBubble() async {
    await _bridge.showOverlayBubble();
  }

  Future<void> hideOverlayBubble() async {
    await _bridge.hideOverlayBubble();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}

final permissionControllerProvider =
    StateNotifierProvider<PermissionController, PermissionControllerState>((ref) {
  return PermissionController(ref.watch(nativeBridgeProvider));
});
