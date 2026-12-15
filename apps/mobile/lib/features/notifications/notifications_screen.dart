import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/theme/svaram_theme.dart';
import '../permissions/permission_controller.dart';
import 'notifications_controller.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(permissionControllerProvider.notifier).refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(permissionControllerProvider.notifier).refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _sendTestPush() async {
    final res = await ref
        .read(permissionControllerProvider.notifier)
        .sendTestNotification(
          title: 'Swaram notifications active',
          body: 'Push alerts and dictation status updates are working on this device.',
          route: '/notifications',
        );
    if (!mounted) return;
    final sent = res['sent'] == true;
    final openedSettings = res['openedSettings'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? 'Native Android notification delivered.'
              : (openedSettings
                  ? 'Enable notifications in Android Settings to receive alerts.'
                  : 'Notification permission is required to display alerts.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final ctrl = ref.read(notificationsControllerProvider.notifier);
    final permState = ref.watch(permissionControllerProvider);
    final perms = permState.snapshot;
    final permCtrl = ref.read(permissionControllerProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        isDark ? SvaramTheme.darkBackground : SvaramTheme.backgroundNeutral;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderLightCool;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final visible = state.visibleItems;

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 360,
            child: IgnorePointer(
              child: Container(
                decoration: SvaramTheme.screenTopGlowDecoration(context),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  child: Row(
                    children: [
                      Material(
                        color: cardColor,
                        shape: const CircleBorder(),
                        elevation: isDark ? 0 : 1,
                        shadowColor: Colors.black.withValues(alpha: 0.06),
                        child: InkWell(
                          key: const Key('notifications_back_button'),
                          customBorder: const CircleBorder(),
                          onTap: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/home');
                            }
                          },
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: borderColor),
                            ),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              size: 20,
                              color: textPrimary,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Notifications',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: const Key('send_test_notification_button'),
                            tooltip: 'Send test notification',
                            onPressed: permState.isBusy ? null : _sendTestPush,
                            icon: const Icon(
                              Icons.notifications_active_outlined,
                              size: 20,
                              color: SvaramTheme.primaryBlue,
                            ),
                          ),
                          if (state.unreadCount > 0)
                            IconButton(
                              key: const Key('mark_all_read_button'),
                              tooltip: 'Mark all as read',
                              onPressed: ctrl.markAllAsRead,
                              icon: const Icon(
                                Icons.done_all_rounded,
                                size: 20,
                                color: SvaramTheme.primaryBlue,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'All (${state.items.length})',
                        active: !state.unreadOnly,
                        isDark: isDark,
                        onTap: () => ctrl.setUnreadOnly(false),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Unread (${state.unreadCount})',
                        active: state.unreadOnly,
                        isDark: isDark,
                        onTap: () => ctrl.setUnreadOnly(true),
                      ),
                      const Spacer(),
                      if (state.items.any((i) => i.isRead))
                        TextButton(
                          onPressed: ctrl.dismissRead,
                          child: const Text(
                            'Clear read',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: SvaramTheme.primaryBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!perms.notifications)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      key: const Key('notifications_permission_banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: SvaramTheme.primaryBlue.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notifications_off_outlined,
                            size: 20,
                            color: SvaramTheme.primaryBlue,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Push notifications are off',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Allow Android notifications to get recording and quota alerts.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            key: const Key('allow_push_notifications_button'),
                            onPressed: permState.isBusy
                                ? null
                                : () => permCtrl.requestNotifications(),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(76, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: Text(
                              perms.notificationStatus ==
                                      NotificationPermissionStatus
                                          .permanentlyDenied
                                  ? 'Settings'
                                  : 'Allow',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: SvaramTheme.primaryBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: SvaramTheme.primaryBlue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              state.error!,
                              style: TextStyle(
                                fontSize: 12,
                                color: textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    color: SvaramTheme.primaryBlue,
                    onRefresh: ctrl.refresh,
                    child: state.isLoading && state.items.isEmpty
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: SvaramTheme.primaryBlue,
                            ),
                          )
                        : visible.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(32),
                                children: [
                                  const SizedBox(height: 60),
                                  Container(
                                    width: 68,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? SvaramTheme.darkSurface
                                          : SvaramTheme.primaryBlueLight,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.notifications_none_rounded,
                                      size: 32,
                                      color: SvaramTheme.primaryBlue,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    state.unreadOnly
                                        ? 'No unread notifications'
                                        : 'You are all caught up',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Quota warnings, permission reminders, and account updates appear here.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: textSecondary,
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                                itemCount: visible.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final item = visible[index];
                                  return _NotificationTile(
                                    item: item,
                                    isDark: isDark,
                                    cardColor: cardColor,
                                    borderColor: item.isRead
                                        ? borderColor
                                        : (isDark
                                            ? SvaramTheme.primaryBlue
                                                .withValues(alpha: 0.55)
                                            : SvaramTheme.skyBorder),
                                    textPrimary: textPrimary,
                                    textSecondary: textSecondary,
                                    onTap: () async {
                                      await ctrl.markAsRead(item.id);
                                      if (context.mounted &&
                                          item.actionRoute != null &&
                                          item.actionRoute!.isNotEmpty) {
                                        context.push(item.actionRoute!);
                                      }
                                    },
                                  );
                                },
                              ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.active,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeBg =
        isDark ? SvaramTheme.primaryBlue : SvaramTheme.textPrimary;
    final inactiveBg = isDark ? SvaramTheme.darkSurface : Colors.white;
    final inactiveBorder =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderLightCool;
    final inactiveText =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? activeBg : inactiveBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : inactiveText,
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.isDark,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  final AppNotificationItem item;
  final bool isDark;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  IconData _iconForCategory(String category) {
    switch (category) {
      case 'setup':
        return Icons.tune_rounded;
      case 'usage':
        return Icons.data_usage_rounded;
      case 'plan':
        return Icons.workspace_premium_rounded;
      case 'milestone':
        return Icons.check_circle_outline_rounded;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('MMM d · h:mm a').format(item.createdAt);
    final iconBg = isDark
        ? SvaramTheme.darkSurfaceElevated
        : SvaramTheme.primaryBlueLight;
    final iconColor = item.category == 'usage' && !item.isRead
        ? SvaramTheme.warningOrange
        : SvaramTheme.primaryBlue;

    return Material(
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor, width: item.isRead ? 1 : 1.3),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _iconForCategory(item.category),
                  size: 20,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: item.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        if (!item.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              color: SvaramTheme.badgeRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.body,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: textSecondary,
                          ),
                        ),
                        if (item.actionRoute != null) ...[
                          const Spacer(),
                          const Text(
                            'Open',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: SvaramTheme.primaryBlue,
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: SvaramTheme.primaryBlue,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
