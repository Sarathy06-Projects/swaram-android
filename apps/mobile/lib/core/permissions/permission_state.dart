enum MicrophonePermissionStatus {
  granted,
  denied,
  permanentlyDenied;

  static MicrophonePermissionStatus fromWire(Object? value, {bool fallbackBool = false}) {
    switch (value) {
      case 'granted':
        return MicrophonePermissionStatus.granted;
      case 'permanently_denied':
        return MicrophonePermissionStatus.permanentlyDenied;
      case 'denied':
        return MicrophonePermissionStatus.denied;
      default:
        return fallbackBool
            ? MicrophonePermissionStatus.granted
            : MicrophonePermissionStatus.denied;
    }
  }
}

enum OverlayPermissionStatus {
  granted,
  notGranted,
  unavailable;

  static OverlayPermissionStatus fromWire(Object? value, {bool fallbackBool = false}) {
    switch (value) {
      case 'granted':
        return OverlayPermissionStatus.granted;
      case 'unavailable':
        return OverlayPermissionStatus.unavailable;
      case 'not_granted':
        return OverlayPermissionStatus.notGranted;
      default:
        return fallbackBool
            ? OverlayPermissionStatus.granted
            : OverlayPermissionStatus.notGranted;
    }
  }
}

enum KeyboardActivationStatus {
  notInstalled,
  disabled,
  enabledNotSelected,
  selected;

  static KeyboardActivationStatus fromWire(
    Object? value, {
    bool fallbackEnabled = false,
    bool fallbackSelected = false,
  }) {
    switch (value) {
      case 'not_installed':
        return KeyboardActivationStatus.notInstalled;
      case 'disabled':
        return KeyboardActivationStatus.disabled;
      case 'enabled_not_selected':
        return KeyboardActivationStatus.enabledNotSelected;
      case 'selected':
        return KeyboardActivationStatus.selected;
      default:
        if (fallbackSelected) return KeyboardActivationStatus.selected;
        if (fallbackEnabled) return KeyboardActivationStatus.enabledNotSelected;
        return KeyboardActivationStatus.disabled;
    }
  }
}

enum NotificationPermissionStatus {
  granted,
  denied,
  permanentlyDenied;

  static NotificationPermissionStatus fromWire(
    Object? value, {
    bool fallbackBool = false,
  }) {
    switch (value) {
      case 'granted':
        return NotificationPermissionStatus.granted;
      case 'permanently_denied':
        return NotificationPermissionStatus.permanentlyDenied;
      case 'denied':
        return NotificationPermissionStatus.denied;
      default:
        return fallbackBool
            ? NotificationPermissionStatus.granted
            : NotificationPermissionStatus.denied;
    }
  }
}

class PermissionSnapshot {
  const PermissionSnapshot({
    required this.microphoneStatus,
    required this.overlayStatus,
    required this.keyboardStatus,
    required this.notifications,
    NotificationPermissionStatus? notificationStatus,
  }) : notificationStatus = notificationStatus ??
            (notifications
                ? NotificationPermissionStatus.granted
                : NotificationPermissionStatus.denied);

  const PermissionSnapshot.empty()
      : microphoneStatus = MicrophonePermissionStatus.denied,
        overlayStatus = OverlayPermissionStatus.notGranted,
        keyboardStatus = KeyboardActivationStatus.disabled,
        notifications = false,
        notificationStatus = NotificationPermissionStatus.denied;

  final MicrophonePermissionStatus microphoneStatus;
  final OverlayPermissionStatus overlayStatus;
  final KeyboardActivationStatus keyboardStatus;
  final bool notifications;
  final NotificationPermissionStatus notificationStatus;

  bool get microphone => microphoneStatus == MicrophonePermissionStatus.granted;
  bool get overlay => overlayStatus == OverlayPermissionStatus.granted;
  bool get keyboardEnabled =>
      keyboardStatus == KeyboardActivationStatus.enabledNotSelected ||
      keyboardStatus == KeyboardActivationStatus.selected;
  bool get keyboardSelected => keyboardStatus == KeyboardActivationStatus.selected;

  int get completedCount {
    var count = 0;
    if (microphone) count++;
    if (overlay) count++;
    if (keyboardSelected) count++;
    return count;
  }

  bool get allCompleted => completedCount == 3;
  bool get isReadyForDictation => microphone && overlay && keyboardEnabled;

  factory PermissionSnapshot.fromMap(Map<Object?, Object?> map) {
    final micBool = (map['microphone'] as bool?) ?? false;
    final overlayBool = (map['overlay'] as bool?) ?? false;
    final kbEnabledBool = (map['keyboardEnabled'] as bool?) ?? false;
    final kbSelectedBool = (map['keyboardSelected'] as bool?) ?? false;

    return PermissionSnapshot(
      microphoneStatus: MicrophonePermissionStatus.fromWire(
        map['microphoneStatus'],
        fallbackBool: micBool,
      ),
      overlayStatus: OverlayPermissionStatus.fromWire(
        map['overlayStatus'],
        fallbackBool: overlayBool,
      ),
      keyboardStatus: KeyboardActivationStatus.fromWire(
        map['keyboardStatus'],
        fallbackEnabled: kbEnabledBool,
        fallbackSelected: kbSelectedBool,
      ),
      notifications: (map['notifications'] as bool?) ?? false,
      notificationStatus: NotificationPermissionStatus.fromWire(
        map['notificationStatus'],
        fallbackBool: (map['notifications'] as bool?) ?? false,
      ),
    );
  }
}
