import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/secure_session_storage.dart';
import '../authentication/auth_controller.dart';
import '../permissions/permission_controller.dart';

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.sourceKey,
    required this.category,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.actionRoute,
    this.isLocalOnly = false,
  });

  final String id;
  final String sourceKey;
  final String category; // setup | plan | usage | milestone | system
  final String title;
  final String body;
  final String? actionRoute;
  final bool isRead;
  final DateTime createdAt;
  final bool isLocalOnly;

  AppNotificationItem copyWith({bool? isRead}) {
    return AppNotificationItem(
      id: id,
      sourceKey: sourceKey,
      category: category,
      title: title,
      body: body,
      actionRoute: actionRoute,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      isLocalOnly: isLocalOnly,
    );
  }

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: json['id'] as String,
      sourceKey: (json['sourceKey'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'system',
      title: (json['title'] as String?) ?? 'Swaram update',
      body: (json['body'] as String?) ?? '',
      actionRoute: json['actionRoute'] as String?,
      isRead: (json['isRead'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '')?.toLocal() ??
              DateTime.now(),
    );
  }
}

class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.isLoading = false,
    this.unreadOnly = false,
    this.error,
  });

  final List<AppNotificationItem> items;
  final bool isLoading;
  final bool unreadOnly;
  final String? error;

  int get unreadCount => items.where((item) => !item.isRead).length;

  List<AppNotificationItem> get visibleItems => unreadOnly
      ? items.where((item) => !item.isRead).toList(growable: false)
      : items;

  NotificationsState copyWith({
    List<AppNotificationItem>? items,
    bool? isLoading,
    bool? unreadOnly,
    String? error,
    bool clearError = false,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class NotificationsController extends StateNotifier<NotificationsState> {
  NotificationsController(
    this._ref,
    this._api,
    this._storage, {
    bool autoRefresh = true,
  }) : super(const NotificationsState()) {
    if (autoRefresh) {
      Future.microtask(refresh);
    }
  }

  final Ref _ref;
  final ApiClient _api;
  final SecureSessionStorage _storage;

  static const _localReadKey = 'svaram_local_read_notifications_v1';
  static const _localDismissedKey = 'svaram_local_dismissed_notifications_v1';
  Set<String> _localReadKeys = {};
  Set<String> _localDismissedKeys = {};
  bool _prefsLoaded = false;

  Future<void> _ensureLocalFlagsLoaded() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final rawRead = await _storage.readValue(_localReadKey);
      if (rawRead != null && rawRead.isNotEmpty) {
        _localReadKeys = Set<String>.from(jsonDecode(rawRead) as List);
      }
      final rawDismissed = await _storage.readValue(_localDismissedKey);
      if (rawDismissed != null && rawDismissed.isNotEmpty) {
        _localDismissedKeys = Set<String>.from(jsonDecode(rawDismissed) as List);
      }
    } catch (_) {
      // Safe fallback to in-memory set
    }
  }

  Future<void> _persistLocalFlags() async {
    try {
      await _storage.writeValue(
        _localReadKey,
        jsonEncode(_localReadKeys.toList()),
      );
      await _storage.writeValue(
        _localDismissedKey,
        jsonEncode(_localDismissedKeys.toList()),
      );
    } catch (_) {}
  }

  Future<void> refresh() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true, clearError: true);
    await _ensureLocalFlagsLoaded();
    if (!mounted) return;

    final auth = _ref.read(authControllerProvider);
    final perms = _ref.read(permissionControllerProvider).snapshot;

    final List<AppNotificationItem> remoteItems = [];
    String? errMsg;

    if (auth.status == AuthStatus.authenticated) {
      try {
        final data = await _api.get('/api/notifications');
        final rawList = (data['notifications'] as List<dynamic>?) ?? const [];
        for (final entry in rawList) {
          remoteItems.add(
            AppNotificationItem.fromJson(entry as Map<String, dynamic>),
          );
        }
      } catch (_) {
        errMsg = 'Showing offline alerts. Pull down to sync latest notifications.';
      }
    } else if (auth.status == AuthStatus.testing) {
      if (!_localDismissedKeys.contains('local_welcome_setup')) {
        remoteItems.add(
          AppNotificationItem(
            id: 'local_welcome_setup',
            sourceKey: 'local_welcome_setup',
            category: 'setup',
            title: 'Set up voice everywhere',
            body:
                'Enable microphone, floating bubble, and Accessibility assistant so dictation inserts text inside any app.',
            actionRoute: '/permissions',
            isRead: _localReadKeys.contains('local_welcome_setup'),
            createdAt: DateTime.now(),
            isLocalOnly: true,
          ),
        );
      }
    }

    final List<AppNotificationItem> combined = [];

    // Live device capability alert whenever required Android permissions are still pending.
    if (!perms.allCompleted &&
        !_localDismissedKeys.contains('local_device_permissions')) {
      final remaining = 3 - perms.completedCount;
      combined.add(
        AppNotificationItem(
          id: 'local_device_permissions',
          sourceKey: 'local_device_permissions',
          category: 'setup',
          title: '$remaining device ${remaining == 1 ? 'permission' : 'permissions'} needed',
          body:
              'Complete Microphone, Floating window, or Accessibility setup to dictate across Android apps.',
          actionRoute: '/permissions',
          isRead: _localReadKeys.contains('local_device_permissions'),
          createdAt: DateTime.now(),
          isLocalOnly: true,
        ),
      );
    }

    combined.addAll(remoteItems);

    if (!mounted) return;
    state = state.copyWith(
      items: combined,
      isLoading: false,
      error: errMsg,
      clearError: errMsg == null,
    );
  }

  void setUnreadOnly(bool value) {
    state = state.copyWith(unreadOnly: value);
  }

  @visibleForTesting
  void seedItems(List<AppNotificationItem> items) {
    state = state.copyWith(items: items, isLoading: false);
  }

  Future<void> markAsRead(String id) async {
    await _ensureLocalFlagsLoaded();
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    final target = state.items[idx];
    if (!target.isRead) {
      final next = List<AppNotificationItem>.from(state.items);
      next[idx] = target.copyWith(isRead: true);
      state = state.copyWith(items: next);
    }

    if (target.isLocalOnly) {
      _localReadKeys.add(target.id);
      await _persistLocalFlags();
      return;
    }

    if (_ref.read(authControllerProvider).status == AuthStatus.authenticated) {
      try {
        await _api.patch('/api/notifications', data: {'notificationId': id});
      } catch (_) {}
    }
  }

  Future<void> markAllAsRead() async {
    await _ensureLocalFlagsLoaded();
    if (state.items.isEmpty) return;

    final next = state.items.map((n) {
      if (n.isLocalOnly) {
        _localReadKeys.add(n.id);
      }
      return n.copyWith(isRead: true);
    }).toList(growable: false);

    state = state.copyWith(items: next);
    await _persistLocalFlags();

    if (_ref.read(authControllerProvider).status == AuthStatus.authenticated) {
      try {
        await _api.patch('/api/notifications', data: {'markAllRead': true});
      } catch (_) {}
    }
  }

  Future<void> dismissRead() async {
    await _ensureLocalFlagsLoaded();
    for (final item in state.items) {
      if (item.isRead && item.isLocalOnly) {
        _localDismissedKeys.add(item.id);
      }
    }
    final remaining =
        state.items.where((n) => !n.isRead).toList(growable: false);
    state = state.copyWith(items: remaining);
    await _persistLocalFlags();

    if (_ref.read(authControllerProvider).status == AuthStatus.authenticated) {
      try {
        await _api.patch('/api/notifications', data: {'dismissRead': true});
      } catch (_) {}
    }
  }
}

final notificationsControllerProvider =
    StateNotifierProvider<NotificationsController, NotificationsState>((ref) {
  ref.watch(authControllerProvider);
  ref.watch(permissionControllerProvider);
  return NotificationsController(
    ref,
    ref.watch(apiClientProvider),
    ref.watch(sessionStorageProvider),
  );
});
