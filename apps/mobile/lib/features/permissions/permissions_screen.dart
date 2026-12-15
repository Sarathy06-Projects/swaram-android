import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/permissions/permission_state.dart';
import '../../core/theme/svaram_theme.dart';
import 'permission_controller.dart';

class PermissionsScreen extends ConsumerStatefulWidget {
  const PermissionsScreen({super.key});

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen>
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

  @override
  Widget build(BuildContext context) {
    final permState = ref.watch(permissionControllerProvider);
    final snapshot = permState.snapshot;
    final controller = ref.read(permissionControllerProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final completedCount = snapshot.completedCount;
    final allDone = snapshot.allCompleted;

    return SvaramAmbientScaffold(
      body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: completedCount / 3,
                          minHeight: 5,
                          backgroundColor: isDark
                              ? SvaramTheme.darkBorder
                              : SvaramTheme.borderNeutral,
                          color: SvaramTheme.primaryBlue,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Setup progress: $completedCount of 3 completed.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: textSecondary,
                            ),
                          ),
                          if (allDone)
                            const Text(
                              'Ready',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: SvaramTheme.successGreen,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'A few things to get\nstarted.',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          letterSpacing: -0.6,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (permState.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: SvaramTheme.dangerRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        permState.errorMessage!,
                        style: const TextStyle(
                          color: SvaramTheme.dangerRed,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    children: [
                      _MicrophonePermissionCard(
                        status: snapshot.microphoneStatus,
                        isLoading:
                            permState.activeAction == PermissionActionType.microphone,
                        isBusy: permState.isBusy,
                        onEnable: controller.requestMicrophone,
                        onOpenSettings: controller.openAppSettings,
                      ),
                      const SizedBox(height: 14),
                      _OverlayPermissionCard(
                        status: snapshot.overlayStatus,
                        isLoading:
                            permState.activeAction == PermissionActionType.overlay,
                        isBusy: permState.isBusy,
                        onEnable: controller.openOverlaySettings,
                      ),
                      const SizedBox(height: 14),
                      _KeyboardPermissionCard(
                        status: snapshot.keyboardStatus,
                        isLoadingEnable: permState.activeAction ==
                            PermissionActionType.keyboardEnable,
                        isLoadingSelect: permState.activeAction ==
                            PermissionActionType.keyboardSelect,
                        isBusy: permState.isBusy,
                        onOpenKeyboardSettings: controller.openKeyboardSettings,
                        onSelectKeyboard: controller.showKeyboardPicker,
                      ),
                      const SizedBox(height: 14),
                      _NotificationPermissionCard(
                        status: snapshot.notificationStatus,
                        isLoading: permState.activeAction ==
                            PermissionActionType.notifications,
                        isBusy: permState.isBusy,
                        onEnable: controller.requestNotifications,
                        onOpenSettings: controller.openAppSettings,
                        onSendTest: () async {
                          final res = await controller.sendTestNotification();
                          if (!context.mounted) return;
                          final sent = res['sent'] == true;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                sent
                                    ? 'Push notification sent to this device.'
                                    : 'Allow notifications to preview system alerts.',
                              ),
                            ),
                          );
                        },
                      ),
                      if (allDone) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: SvaramTheme.successGreen.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: SvaramTheme.successGreen.withValues(alpha: 0.3),
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: SvaramTheme.successGreen,
                                size: 20,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "You're all set. Swaram is ready.",
                                  style: TextStyle(
                                    color: SvaramTheme.successGreen,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: FilledButton(
                    onPressed: () => context.go('/home'),
                    child: Text(allDone ? 'Continue' : 'Continue for now'),
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

class _MicrophonePermissionCard extends StatelessWidget {
  const _MicrophonePermissionCard({
    required this.status,
    required this.isLoading,
    required this.isBusy,
    required this.onEnable,
    required this.onOpenSettings,
  });

  final MicrophonePermissionStatus status;
  final bool isLoading;
  final bool isBusy;
  final VoidCallback onEnable;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final isGranted = status == MicrophonePermissionStatus.granted;
    final isPermanent = status == MicrophonePermissionStatus.permanentlyDenied;

    return _PermissionCardShell(
      icon: Icons.mic_rounded,
      iconColor: SvaramTheme.primaryBlue,
      iconBgLight: const Color(0xFFE3F3FF),
      title: 'Microphone access',
      description: 'Required to capture your voice when you start recording.',
      bottomRow: isGranted
          ? const _EnabledActiveRow()
          : _ActionStatusRow(
              statusText: isPermanent ? 'Permission denied' : 'Not enabled',
              buttonLabel: isPermanent ? 'Open Settings' : 'Enable',
              isLoading: isLoading,
              onPressed: isBusy
                  ? null
                  : (isPermanent ? onOpenSettings : onEnable),
            ),
    );
  }
}

class _OverlayPermissionCard extends StatelessWidget {
  const _OverlayPermissionCard({
    required this.status,
    required this.isLoading,
    required this.isBusy,
    required this.onEnable,
  });

  final OverlayPermissionStatus status;
  final bool isLoading;
  final bool isBusy;
  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final isGranted = status == OverlayPermissionStatus.granted;
    final isUnavailable = status == OverlayPermissionStatus.unavailable;

    return _PermissionCardShell(
      icon: Icons.picture_in_picture_alt_rounded,
      iconColor: SvaramTheme.warningOrange,
      iconBgLight: const Color(0xFFFFF1E6),
      title: 'Floating window access',
      description: 'Allows the microphone bubble to appear above other applications.',
      bottomRow: isGranted
          ? const _EnabledActiveRow()
          : _ActionStatusRow(
              statusText: isUnavailable ? 'Unavailable on device' : 'Not enabled',
              buttonLabel: 'Enable',
              isLoading: isLoading,
              onPressed: (isBusy || isUnavailable) ? null : onEnable,
            ),
    );
  }
}

class _KeyboardPermissionCard extends StatelessWidget {
  const _KeyboardPermissionCard({
    required this.status,
    required this.isLoadingEnable,
    required this.isLoadingSelect,
    required this.isBusy,
    required this.onOpenKeyboardSettings,
    required this.onSelectKeyboard,
  });

  final KeyboardActivationStatus status;
  final bool isLoadingEnable;
  final bool isLoadingSelect;
  final bool isBusy;
  final VoidCallback onOpenKeyboardSettings;
  final VoidCallback onSelectKeyboard;

  @override
  Widget build(BuildContext context) {
    Widget bottom;
    switch (status) {
      case KeyboardActivationStatus.selected:
        bottom = const _EnabledActiveRow();
        break;
      case KeyboardActivationStatus.enabledNotSelected:
        bottom = _ActionStatusRow(
          statusText: 'Enabled · Not active',
          buttonLabel: 'Select Keyboard',
          isLoading: isLoadingSelect,
          onPressed: isBusy ? null : onSelectKeyboard,
        );
        break;
      case KeyboardActivationStatus.disabled:
        bottom = _ActionStatusRow(
          statusText: 'Not enabled',
          buttonLabel: 'Enable',
          isLoading: isLoadingEnable,
          onPressed: isBusy ? null : onOpenKeyboardSettings,
        );
        break;
      case KeyboardActivationStatus.notInstalled:
        bottom = _ActionStatusRow(
          statusText: 'Not installed',
          buttonLabel: 'Open Settings',
          isLoading: isLoadingEnable,
          onPressed: isBusy ? null : onOpenKeyboardSettings,
        );
        break;
    }

    return _PermissionCardShell(
      icon: Icons.keyboard_rounded,
      iconColor: SvaramTheme.infoBlue,
      iconBgLight: const Color(0xFFEAF2FF),
      title: 'Keyboard activation',
      description:
          'Allows Swaram to insert transcribed text into the active text field.',
      bottomRow: bottom,
    );
  }
}

class _NotificationPermissionCard extends StatelessWidget {
  const _NotificationPermissionCard({
    required this.status,
    required this.isLoading,
    required this.isBusy,
    required this.onEnable,
    required this.onOpenSettings,
    required this.onSendTest,
  });

  final NotificationPermissionStatus status;
  final bool isLoading;
  final bool isBusy;
  final VoidCallback onEnable;
  final VoidCallback onOpenSettings;
  final VoidCallback onSendTest;

  @override
  Widget build(BuildContext context) {
    final isGranted = status == NotificationPermissionStatus.granted;
    final isPermanent = status == NotificationPermissionStatus.permanentlyDenied;

    return _PermissionCardShell(
      icon: Icons.notifications_active_rounded,
      iconColor: SvaramTheme.primaryBlue,
      iconBgLight: const Color(0xFFE3F3FF),
      title: 'Push notifications',
      description: 'Displays recording controls, setup alerts, and usage updates.',
      bottomRow: isGranted
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(child: _EnabledActiveRow()),
                const SizedBox(width: 8),
                TextButton(
                  key: const Key('permissions_send_test_notification'),
                  onPressed: isBusy ? null : onSendTest,
                  child: const Text('Test alert'),
                ),
              ],
            )
          : _ActionStatusRow(
              statusText: isPermanent ? 'Permission denied' : 'Not enabled',
              buttonLabel: isPermanent ? 'Open Settings' : 'Enable',
              isLoading: isLoading,
              onPressed: isBusy ? null : (isPermanent ? onOpenSettings : onEnable),
            ),
    );
  }
}

class _PermissionCardShell extends StatelessWidget {
  const _PermissionCardShell({
    required this.icon,
    required this.iconColor,
    required this.iconBgLight,
    required this.title,
    required this.description,
    required this.bottomRow,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBgLight;
  final String title;
  final String description;
  final Widget bottomRow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isDark ? iconColor.withValues(alpha: 0.18) : iconBgLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: borderColor),
          const SizedBox(height: 12),
          bottomRow,
        ],
      ),
    );
  }
}

class _EnabledActiveRow extends StatelessWidget {
  const _EnabledActiveRow();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: SvaramTheme.successGreen.withValues(alpha: isDark ? 0.2 : 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: SvaramTheme.successGreen,
                size: 15,
              ),
              SizedBox(width: 5),
              Text(
                'Enabled',
                style: TextStyle(
                  color: SvaramTheme.successGreen,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Text(
          'Active',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: secondaryColor,
          ),
        ),
      ],
    );
  }
}

class _ActionStatusRow extends StatelessWidget {
  const _ActionStatusRow({
    required this.statusText,
    required this.buttonLabel,
    required this.isLoading,
    required this.onPressed,
  });

  final String statusText;
  final String buttonLabel;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            statusText,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: secondaryColor,
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 36,
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(88, 36),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              backgroundColor:
                  isDark ? SvaramTheme.primaryBlue : SvaramTheme.textPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: onPressed,
            child: isLoading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(buttonLabel),
          ),
        ),
      ],
    );
  }
}
