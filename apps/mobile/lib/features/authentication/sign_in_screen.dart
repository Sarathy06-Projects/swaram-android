import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../languages/languages_controller.dart';
import '../permissions/permission_controller.dart';
import '../usage/usage_controller.dart';
import 'auth_controller.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _preparingWorkspace = false;

  Future<void> _onAuthenticated() async {
    setState(() => _preparingWorkspace = true);
    try {
      ref.invalidate(usageSummaryProvider);
      ref.invalidate(transcriptHistoryProvider);
      await ref.read(languagePreferencesProvider.notifier).loadFromServer();
      await ref.read(permissionControllerProvider.notifier).refresh();
      if (!mounted) return;
      final perms = ref.read(permissionControllerProvider).snapshot;
      context.go(perms.isReadyForDictation ? '/home' : '/permissions');
    } finally {
      if (mounted) {
        setState(() => _preparingWorkspace = false);
      }
    }
  }

  List<SvaramLoaderStep> _buildAuthSteps(AuthState auth) {
    final stage =
        _preparingWorkspace ? AuthLoadingStage.none : auth.loadingStage;

    if (_preparingWorkspace) {
      return const [
        SvaramLoaderStep(
          title: 'Google account',
          subtitle: 'Account selected cleanly',
          status: SvaramStepStatus.completed,
        ),
        SvaramLoaderStep(
          title: 'Verifying session',
          subtitle: 'Security handshake verified',
          status: SvaramStepStatus.completed,
        ),
        SvaramLoaderStep(
          title: 'Loading workspace',
          subtitle: 'Fetching usage quota, language prefs & permissions...',
          status: SvaramStepStatus.active,
        ),
      ];
    }

    final googleDone = stage == AuthLoadingStage.verifyingBackend ||
        stage == AuthLoadingStage.persistingSession;

    return [
      SvaramLoaderStep(
        title: 'Google account',
        subtitle: googleDone
            ? 'Google credentials received'
            : 'Choose your Google account in the prompt...',
        status:
            googleDone ? SvaramStepStatus.completed : SvaramStepStatus.active,
      ),
      SvaramLoaderStep(
        title: 'Verifying session',
        subtitle: stage == AuthLoadingStage.persistingSession
            ? 'Swaram session verified'
            : (stage == AuthLoadingStage.verifyingBackend
                ? 'Validating Google identity & issuing secure token...'
                : 'Waiting for Google sign-in'),
        status: stage == AuthLoadingStage.persistingSession
            ? SvaramStepStatus.completed
            : (stage == AuthLoadingStage.verifyingBackend
                ? SvaramStepStatus.active
                : SvaramStepStatus.pending),
      ),
      SvaramLoaderStep(
        title: 'Loading workspace',
        subtitle: stage == AuthLoadingStage.persistingSession
            ? 'Securing encrypted session on your phone...'
            : 'Syncs quota, language prefs & setup status',
        status: stage == AuthLoadingStage.persistingSession
            ? SvaramStepStatus.active
            : SvaramStepStatus.pending,
      ),
    ];
  }

  String _buttonLabel(AuthState auth) {
    if (_preparingWorkspace) return 'Preparing your workspace...';
    return switch (auth.loadingStage) {
      AuthLoadingStage.googleAccountPicker => 'Connecting to Google...',
      AuthLoadingStage.verifyingBackend => 'Verifying account...',
      AuthLoadingStage.persistingSession => 'Securing session...',
      _ => 'Signing in...',
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isLoading =
        auth.status == AuthStatus.authenticating || _preparingWorkspace;

    final content = SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(15, 17, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 358),
          child: _card(auth, isLoading),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(builder: (context, box) {
        if (box.maxWidth >= 640 && box.maxWidth > box.maxHeight) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
                child: Image.asset('assets/images/sign_in.png',
                    fit: BoxFit.cover, excludeFromSemantics: true)),
            Expanded(
                child: SafeArea(
                    bottom: false,
                    child: Center(
                      child: SingleChildScrollView(child: content),
                    ))),
          ]);
        }
        return Stack(fit: StackFit.expand, children: [
          const _SignInArtwork(),
          SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SingleChildScrollView(
                reverse: true,
                child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(34)),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 41.85, sigmaY: 41.85),
                    child: ColoredBox(
                        color: const Color(0xebffffff), child: content),
                  ),
                ),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Widget _card(AuthState auth, bool isLoading) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(
        padding: const EdgeInsets.only(right: 14),
        child: CircleAvatar(
          radius: 33,
          backgroundColor: Colors.black,
          child: Image.asset('assets/images/swaram_logo_nobg.png',
              width: 48, height: 48, semanticLabel: 'Swaram'),
        ),
      ),
      const SizedBox(height: 19),
      Padding(
        padding: const EdgeInsets.only(right: 22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 282),
          child: const Text(
            'Studies show speaking saves more time and effort\nthan typing...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 20.2,
              height: 23 / 20.2,
              fontWeight: FontWeight.w500,
              color: Color(0xff252525),
            ),
          ),
        ),
      ),
      _actions(auth, isLoading),
      const SizedBox(height: 16),
      _privacyFooter(),
    ]);
  }

  Widget _actions(AuthState auth, bool isLoading) {
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 17.5),
        child: Column(children: [
          if (isLoading) ...[
            const SizedBox(height: 22),
            SvaramStepLoaderCard(
              key: const Key('signin_step_loader'),
              steps: _buildAuthSteps(auth),
            ),
          ] else if (auth.errorMessage != null) ...[
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                auth.errorMessage!,
                style: const TextStyle(
                  color: SvaramTheme.dangerRed,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          DecoratedBox(
            decoration: const ShapeDecoration(
              shape: StadiumBorder(),
              shadows: [
                BoxShadow(
                    color: Color(0x1f000000),
                    blurRadius: 20,
                    offset: Offset(0, 6))
              ],
            ),
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xff18181b),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xff18181b),
                  disabledForegroundColor: Colors.white,
                  textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      height: 20 / 14),
                  minimumSize: const Size.fromHeight(48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  shape: const StadiumBorder()),
              onPressed: isLoading
                  ? null
                  : () async {
                      final ok = await ref
                          .read(authControllerProvider.notifier)
                          .signInWithGoogle();
                      if (ok && mounted) {
                        await _onAuthenticated();
                      }
                    },
              child: isLoading
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(child: Text(_buttonLabel(auth))),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CustomPaint(
                            size: Size.square(18), painter: _GoogleMark()),
                        const SizedBox(width: 8),
                        const Flexible(
                            child: Text('Continue with Google',
                                textAlign: TextAlign.center)),
                      ],
                    ),
            ),
          ),
          if (kDebugMode &&
              (AppConfig.apiBaseUrl.contains('127.0.0.1') ||
                  AppConfig.apiBaseUrl.contains('localhost'))) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      final ok = await ref
                          .read(authControllerProvider.notifier)
                          .enterTestingSession();
                      if (ok && mounted) {
                        await _onAuthenticated();
                      }
                    },
              child: Text(
                'Use local dev test session',
                style: TextStyle(fontSize: 13, color: const Color(0xff575551)),
              ),
            ),
          ],
        ]));
  }

  Widget _privacyFooter() {
    const caption = TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
        color: Color(0xff575551));
    const link = TextStyle(decoration: TextDecoration.underline);
    return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(LucideIcons.lockKeyhole, size: 13, color: Color(0xff575551)),
            SizedBox(width: 6),
            Flexible(
                child: Text('Audio is sent to Deepgram for transcription.',
                    style: caption, textAlign: TextAlign.center)),
          ]),
          SizedBox(height: 6),
          Text.rich(
              TextSpan(style: caption, children: [
                TextSpan(text: 'By continuing, you agree to our '),
                TextSpan(text: 'Terms', style: link),
                TextSpan(text: ' and '),
                TextSpan(text: 'Privacy Policy', style: link),
                TextSpan(text: '.'),
              ]),
              textAlign: TextAlign.center),
        ]));
  }
}

class _SignInArtwork extends StatelessWidget {
  const _SignInArtwork();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      // The 393 x 865 frame shows the phone at the panel edge, 540 px down.
      // Keep that focal point above the panel on shorter screens.
      final panelTop = (box.maxHeight - 325).clamp(0.0, box.maxHeight);
      final height = (panelTop * 777 / 540).clamp(
        box.maxWidth.clamp(0.0, 440.0) * 16 / 9,
        box.maxWidth * 2.25,
      );
      final top = (panelTop - height * 0.787).clamp(-height * 0.39, 0.0);
      return Stack(children: [
        Positioned(
          top: top,
          left: (box.maxWidth - height * 9 / 16) / 2,
          height: height,
          width: height * 9 / 16,
          child: Image.asset('assets/images/sign_in.png',
              excludeFromSemantics: true),
        ),
      ]);
    });
  }
}

// The four vector paths from the 18 x 18 Google mark in the supplied design.
class _GoogleMark extends CustomPainter {
  const _GoogleMark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
        Path()
          ..moveTo(17.64, 9.205)
          ..cubicTo(17.64, 8.566, 17.583, 7.953, 17.476, 7.364)
          ..lineTo(9, 7.364)
          ..lineTo(9, 10.845)
          ..lineTo(13.844, 10.845)
          ..cubicTo(13.635, 11.97, 13.001, 12.923, 12.048, 13.561)
          ..lineTo(12.048, 15.819)
          ..lineTo(14.956, 15.819)
          ..cubicTo(16.658, 14.253, 17.64, 11.945, 17.64, 9.205)
          ..close(),
        Paint()..color = const Color(0xff4285f4));
    canvas.drawPath(
        Path()
          ..moveTo(9, 18)
          ..cubicTo(11.43, 18, 13.467, 17.194, 14.956, 15.819)
          ..lineTo(12.048, 13.561)
          ..cubicTo(11.242, 14.101, 10.211, 14.421, 9, 14.421)
          ..cubicTo(6.656, 14.421, 4.672, 12.837, 3.964, 10.71)
          ..lineTo(0.957, 10.71)
          ..lineTo(0.957, 13.042)
          ..cubicTo(2.438, 15.983, 5.482, 18, 9, 18)
          ..close(),
        Paint()..color = const Color(0xff34a853));
    canvas.drawPath(
        Path()
          ..moveTo(3.964, 10.71)
          ..cubicTo(3.784, 10.17, 3.682, 9.593, 3.682, 9)
          ..cubicTo(3.682, 8.407, 3.784, 7.83, 3.964, 7.29)
          ..lineTo(3.964, 4.958)
          ..lineTo(0.957, 4.958)
          ..cubicTo(0.348, 6.173, 0, 7.548, 0, 9)
          ..cubicTo(0, 10.452, 0.348, 11.827, 0.957, 13.042)
          ..lineTo(3.964, 10.71)
          ..close(),
        Paint()..color = const Color(0xfffbbc05));
    canvas.drawPath(
        Path()
          ..moveTo(9, 3.58)
          ..cubicTo(10.321, 3.58, 11.508, 4.034, 12.44, 4.925)
          ..lineTo(15.022, 2.344)
          ..cubicTo(13.463, 0.892, 11.426, 0, 9, 0)
          ..cubicTo(5.482, 0, 2.438, 2.017, 0.957, 4.958)
          ..lineTo(3.964, 7.29)
          ..cubicTo(4.672, 5.163, 6.656, 3.58, 9, 3.58)
          ..close(),
        Paint()..color = const Color(0xffea4335));
  }

  @override
  bool shouldRepaint(_GoogleMark oldDelegate) => false;
}
