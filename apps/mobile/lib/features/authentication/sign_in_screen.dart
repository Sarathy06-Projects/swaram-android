import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/config/app_config.dart';
import '../../core/services/legal_links.dart';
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
  late final TapGestureRecognizer _termsRecognizer = TapGestureRecognizer()
    ..onTap = () => _openLegal(LegalLinks.terms);
  late final TapGestureRecognizer _privacyRecognizer = TapGestureRecognizer()
    ..onTap = () => _openLegal(LegalLinks.privacy);

  Future<void> _openLegal(Uri url) async {
    final opened = await LegalLinks.open(url);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Could not open the page. Please try again.')),
      );
    }
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  Future<void> _onAuthenticated() async {
    setState(() => _preparingWorkspace = true);
    try {
      ref.invalidate(usageSummaryProvider);
      ref.invalidate(transcriptHistoryProvider);
      await Future.wait([
        ref.read(languagePreferencesProvider.notifier).loadFromServer(),
        ref.read(permissionControllerProvider.notifier).refresh(),
      ]);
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

    final content = Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(17, 16, 17, 0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 358),
          child: _card(auth, isLoading),
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(builder: (context, box) {
          final landscape = box.maxWidth >= 640 && box.maxWidth > box.maxHeight;
          final safeContent = SafeArea(
            minimum: EdgeInsets.only(top: landscape ? 0 : 54, bottom: 34),
            child: content,
          );
          if (landscape) {
            return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Expanded(child: _SignInArtwork()),
                  Expanded(child: safeContent),
                ]);
          }
          return Stack(fit: StackFit.expand, children: [
            const _SignInArtwork(),
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 54,
              child: ColoredBox(color: Colors.black),
            ),
            safeContent,
          ]);
        }),
      ),
    );
  }

  Widget _card(AuthState auth, bool isLoading) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      CircleAvatar(
        radius: 37.5,
        backgroundColor: Colors.black,
        child: Image.asset('assets/images/swaram_logo_nobg.png',
            width: 51, height: 51, semanticLabel: 'Swaram'),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.only(right: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 323),
          child: const Text(
            'Studies show speaking saves more time and effort\nthan typing...',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'AncizarSerif',
              fontSize: 24,
              height: 24.2778 / 24,
              fontWeight: FontWeight.w400,
              color: Colors.white,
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
          const SizedBox(height: 25),
          DecoratedBox(
            decoration: const ShapeDecoration(
              shape: StadiumBorder(),
              shadows: [
                BoxShadow(
                    color: Color(0x1f18181b),
                    blurRadius: 20,
                    offset: Offset(0, 6))
              ],
            ),
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: Colors.white,
                  disabledForegroundColor: Colors.black,
                  textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                      height: 20 / 16),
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
                            color: Colors.black,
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
                style: TextStyle(fontSize: 13, color: Colors.white),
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
        color: Colors.white);
    const link = TextStyle(decoration: TextDecoration.underline);
    return Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(LucideIcons.lockKeyhole, size: 13, color: Colors.white),
            SizedBox(width: 6),
            Flexible(
                child: Text('Audio is sent to Deepgram for transcription.',
                    style: caption, textAlign: TextAlign.center)),
          ]),
          SizedBox(height: 6),
          Text.rich(
              TextSpan(style: caption, children: [
                TextSpan(text: 'By continuing, you agree to our '),
                TextSpan(
                    text: 'Terms', style: link, recognizer: _termsRecognizer),
                TextSpan(text: ' and '),
                TextSpan(
                    text: 'Privacy Policy',
                    style: link,
                    recognizer: _privacyRecognizer),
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
    return Stack(fit: StackFit.expand, children: [
      Image.asset(
        'assets/images/sign_in.png',
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        excludeFromSemantics: true,
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.50, 0.575, 0.6125, 0.6625, 0.7125, 0.81],
            colors: [
              Color(0x00020202),
              Color(0x33020202),
              Color(0x57020202),
              Color(0xa8020202),
              Color(0xd9020202),
              Color(0xff020202),
            ],
          ),
        ),
      ),
    ]);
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
