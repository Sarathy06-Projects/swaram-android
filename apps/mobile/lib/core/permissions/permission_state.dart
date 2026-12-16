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

enum AccessibilityServiceStatus {
  enabled,
  disabled;

  static AccessibilityServiceStatus fromWire(
    Object? value, {
    bool fallbackBool = false,
  }) {
    switch (value) {
      case 'enabled':
        return AccessibilityServiceStatus.enabled;
      case 'disabled':
        return AccessibilityServiceStatus.disabled;
      default:
        return fallbackBool
            ? AccessibilityServiceStatus.enabled
            : AccessibilityServiceStatus.disabled;
    }
  }
}

class PermissionSnapshot {
  const PermissionSnapshot({
    required this.microphoneStatus,
    required this.overlayStatus,
    required this.notifications,
    this.accessibilityStatus = AccessibilityServiceStatus.disabled,
    this.assistantState = 'HIDDEN',
    NotificationPermissionStatus? notificationStatus,
  }) : notificationStatus = notificationStatus ??
            (notifications
                ? NotificationPermissionStatus.granted
                : NotificationPermissionStatus.denied);

  const PermissionSnapshot.empty()
      : microphoneStatus = MicrophonePermissionStatus.denied,
        overlayStatus = OverlayPermissionStatus.notGranted,
        accessibilityStatus = AccessibilityServiceStatus.disabled,
        assistantState = 'HIDDEN',
        notifications = false,
        notificationStatus = NotificationPermissionStatus.denied;

  final MicrophonePermissionStatus microphoneStatus;
  final OverlayPermissionStatus overlayStatus;
  final AccessibilityServiceStatus accessibilityStatus;
  final String assistantState;
  final bool notifications;
  final NotificationPermissionStatus notificationStatus;

  bool get microphone => microphoneStatus == MicrophonePermissionStatus.granted;
  bool get overlay => overlayStatus == OverlayPermissionStatus.granted;
  bool get accessibility => accessibilityStatus == AccessibilityServiceStatus.enabled;

  int get completedCount {
    var count = 0;
    if (microphone) count++;
    if (overlay) count++;
    if (accessibility) count++;
    return count;
  }

  bool get allCompleted => completedCount == 3;
  bool get isReadyForDictation => microphone && overlay && accessibility;

  factory PermissionSnapshot.fromMap(Map<Object?, Object?> map) {
    final micBool = (map['microphone'] as bool?) ?? false;
    final overlayBool = (map['overlay'] as bool?) ?? false;
    final accBool = (map['accessibility'] as bool?) ?? false;

    return PermissionSnapshot(
      microphoneStatus: MicrophonePermissionStatus.fromWire(
        map['microphoneStatus'],
        fallbackBool: micBool,
      ),
      overlayStatus: OverlayPermissionStatus.fromWire(
        map['overlayStatus'],
        fallbackBool: overlayBool,
      ),
      accessibilityStatus: AccessibilityServiceStatus.fromWire(
        map['accessibilityStatus'],
        fallbackBool: accBool,
      ),
      assistantState: (map['assistantState'] as String?) ?? 'HIDDEN',
      notifications: (map['notifications'] as bool?) ?? false,
      notificationStatus: NotificationPermissionStatus.fromWire(
        map['notificationStatus'],
        fallbackBool: (map['notifications'] as bool?) ?? false,
      ),
    );
  }
}
