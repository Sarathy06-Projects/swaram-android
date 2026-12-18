import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SvaramTheme {
  const SvaramTheme._();

  // Blue & Sky palette extracted from Swaram_Samples.fig (Light & Dark modes)
  static const Color primaryBlue = Color(0xFF4697CF);
  static const Color primaryBlueDark = Color(0xFF0E5F97);
  static const Color primaryBlueDeep = Color(0xFF0D3D5E);
  static const Color primaryBlueWave = Color(0xFF2876AC);
  static const Color primaryBlueLink = Color(0xFF5BA0CF);
  static const Color primaryBlueLight = Color(0xFFE3F3FF);
  static const Color skyBorder = Color(0xFF98D5FF);
  static const Color skyGlow = Color(0xFFDFF0FF);
  static const Color skyGlowDark = Color(0xFF58B8E8);

  // Light surfaces & neutrals
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color backgroundNeutral = Color(0xFFFFFFFF);
  static const Color backgroundSubtle = Color(0xFFF6F8FB);
  static const Color borderNeutral = Color(0xFFEAE7E1);
  static const Color borderLightCool = Color(0xFFE5EAF0);
  static const Color textPrimary = Color(0xFF18181B);
  static const Color textSecondary = Color(0xFF575551);

  // Dark surfaces (black / charcoal grey / blue from Figma Dark mode sample)
  static const Color darkBackground = Color(0xFF111318);
  static const Color darkSurface = Color(0xFF181B22);
  static const Color darkSurfaceElevated = Color(0xFF21252E);
  static const Color darkBorder = Color(0xFF2A2E39);
  static const Color darkTextPrimary = Color(0xFFF1F3F7);
  static const Color darkTextSecondary = Color(0xFFA5ABB8);

  // Status colors
  static const Color dangerRed = Color(0xFFE53935);
  static const Color badgeRed = Color(0xFFF43F5E);
  static const Color successGreen = Color(0xFF16A34A);
  static const Color warningOrange = Color(0xFFEA580C);
  static const Color infoBlue = Color(0xFF4697CF);

  static BoxDecoration screenTopGlowDecoration(BuildContext context, {bool home = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -1.05),
          radius: 1.25,
          colors: [
            const Color(0xFF4FB8F6).withValues(alpha: 0.68),
            const Color(0xFF2B84C2).withValues(alpha: 0.36),
            const Color(0xFF153754).withValues(alpha: 0.14),
            darkBackground.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.36, 0.68, 1.0],
        ),
      );
    }
    if (!home) return const BoxDecoration();
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFB3DEFF),
          const Color(0xFFD5EDFF).withValues(alpha: 0.88),
          const Color(0xFFEEF7FF).withValues(alpha: 0.55),
          surfaceWhite.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.32, 0.68, 1.0],
      ),
    );
  }

  static const statusBar = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryBlue,
      primary: primaryBlue,
      secondary: primaryBlueDark,
      surface: surfaceWhite,
      error: dangerRed,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: backgroundNeutral,
      appBarTheme: const AppBarTheme(
        systemOverlayStyle: statusBar,
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: borderLightCool),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: textPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: borderNeutral),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return textPrimary;
          return const Color(0xFFD5D9E2);
        }),
      ),
    );
  }

//   static ThemeData dark() {
//     final colorScheme = ColorScheme.fromSeed(
//       seedColor: primaryBlue,
//       primary: primaryBlue,
//       secondary: skyGlowDark,
//       surface: darkSurface,
//       error: dangerRed,
//       brightness: Brightness.dark,
//     );

//     return ThemeData(
//       useMaterial3: true,
//       colorScheme: colorScheme,
//       scaffoldBackgroundColor: darkBackground,
//       appBarTheme: const AppBarTheme(
//         backgroundColor: Colors.transparent,
//         foregroundColor: darkTextPrimary,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         centerTitle: false,
//         titleTextStyle: TextStyle(
//           color: darkTextPrimary,
//           fontSize: 20,
//           fontWeight: FontWeight.w600,
//           letterSpacing: -0.3,
//         ),
//       ),
//       cardTheme: CardThemeData(
//         color: darkSurface,
//         elevation: 0,
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(24),
//           side: const BorderSide(color: darkBorder),
//         ),
//         margin: EdgeInsets.zero,
//       ),
//       filledButtonTheme: FilledButtonThemeData(
//         style: FilledButton.styleFrom(
//           backgroundColor: primaryBlue,
//           foregroundColor: Colors.white,
//           minimumSize: const Size.fromHeight(52),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(28),
//           ),
//           textStyle: const TextStyle(
//             fontSize: 15,
//             fontWeight: FontWeight.w600,
//           ),
//         ),
//       ),
//       outlinedButtonTheme: OutlinedButtonThemeData(
//         style: OutlinedButton.styleFrom(
//           foregroundColor: darkTextPrimary,
//           minimumSize: const Size.fromHeight(48),
//           side: const BorderSide(color: darkBorder),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(24),
//           ),
//         ),
//       ),
//       switchTheme: SwitchThemeData(
//         thumbColor: WidgetStateProperty.all(Colors.white),
//         trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
//         trackColor: WidgetStateProperty.resolveWith((states) {
//           if (states.contains(WidgetState.selected)) return primaryBlue;
//           return darkSurfaceElevated;
//         }),
//       ),
//     );
//   }
}

/// Shared Scaffold providing the ambient Light sky-blue and bright Dark horizon
/// gradient behind the app bar and top cards across every Svaram screen.
class SvaramAmbientScaffold extends StatelessWidget {
  const SvaramAmbientScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.glowHeight = 360,
    this.backgroundColor,
    this.wrapBodyInSafeArea = true,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final double glowHeight;
  final Color? backgroundColor;
  final bool wrapBodyInSafeArea;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        isDark ? SvaramTheme.darkBackground : SvaramTheme.backgroundNeutral;

    return Scaffold(
      backgroundColor: backgroundColor ?? bgColor,
      extendBodyBehindAppBar: appBar != null,
      appBar: appBar,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: glowHeight,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: SvaramTheme.screenTopGlowDecoration(context),
              ),
            ),
          ),
          if (wrapBodyInSafeArea)
            SafeArea(bottom: false, child: body)
          else
            body,
        ],
      ),
    );
  }
}
