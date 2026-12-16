import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextOrFinish() {
    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      context.go('/sign-in');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return SvaramAmbientScaffold(
      body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipOval(
                            child: Image.asset(
                              'assets/images/swaram_logo.png',
                              width: 28,
                              height: 28,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            'Swaram',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => context.go('/sign-in'),
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            color: textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: (index) => setState(() => _currentPage = index),
                      children: const [
                        _OnboardingSlide(
                          illustration: _SpeakIllustration(),
                          title: 'Speak instead of type.',
                          subtitle:
                              'Turn natural speech into clean, punctuated text across your favorite Android apps.',
                        ),
                        _OnboardingSlide(
                          illustration: _LanguagesIllustration(),
                          title: 'Your languages.\nOne voice.',
                          subtitle:
                              'Speak naturally in English, Indian scripts, and 100+ supported languages worldwide.',
                        ),
                        _OnboardingSlide(
                          illustration: _EverywhereIllustration(),
                          title: 'Ready wherever\nyou type.',
                          subtitle:
                              'Tap the floating mic bubble to dictate into any field across your Android apps.',
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (index) {
                      final active = index == _currentPage;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 22 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: active
                              ? (isDark ? SvaramTheme.primaryBlue : textPrimary)
                              : (isDark
                                  ? SvaramTheme.darkBorder
                                  : SvaramTheme.borderNeutral),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _nextOrFinish,
                    child: Text(_currentPage == 2 ? 'Get started' : 'Continue'),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
    );
  }
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({
    required this.illustration,
    required this.title,
    required this.subtitle,
  });

  final Widget illustration;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: illustration),
        const SizedBox(height: 28),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.18,
            letterSpacing: -0.6,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SpeakIllustration extends StatelessWidget {
  const _SpeakIllustration();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            SvaramTheme.primaryBlue.withValues(alpha: 0.16),
            Colors.transparent,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/images/swaram_logo.png',
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                Icons.graphic_eq_rounded,
                size: 36,
                color: SvaramTheme.primaryBlue.withValues(alpha: 0.7),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? SvaramTheme.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Text(
              '"Send the updated notes by 5 PM."',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguagesIllustration extends StatelessWidget {
  const _LanguagesIllustration();

  static final List<LanguageCapability> _orderedLanguages = () {
    final ordered = <LanguageCapability>[];
    final english = findSpeechLanguage('en');
    if (english != null) ordered.add(english);
    for (final lang in kRomanizedLanguages) {
      if (lang.code != 'en') ordered.add(lang);
    }
    for (final lang in kSpeechLanguages) {
      if (!ordered.any((existing) => existing.code == lang.code)) {
        ordered.add(lang);
      }
    }
    return ordered;
  }();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark
        ? const [
            (bg: Color(0xFF1C212C), fg: Color(0xFFF3F6FB)),
            (bg: Color(0xFF281D19), fg: Color(0xFFFDBA74)),
            (bg: Color(0xFF122738), fg: Color(0xFF7DD3FC)),
            (bg: Color(0xFF1A2234), fg: Color(0xFF93C5FD)),
            (bg: Color(0xFF122922), fg: Color(0xFF6EE7B7)),
          ]
        : const [
            (bg: Color(0xFFFFFFFF), fg: Color(0xFF18181B)),
            (bg: Color(0xFFFFEDE3), fg: Color(0xFFC2410C)),
            (bg: Color(0xFFE3F3FF), fg: Color(0xFF0E5F97)),
            (bg: Color(0xFFEAF2FF), fg: Color(0xFF1D4ED8)),
            (bg: Color(0xFFECFDF5), fg: Color(0xFF047857)),
          ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Container(
            constraints: const BoxConstraints(maxHeight: 270),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? SvaramTheme.darkSurface.withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark
                    ? SvaramTheme.darkBorder
                    : SvaramTheme.borderNeutral,
              ),
            ),
            child: SingleChildScrollView(
              key: const Key('onboarding_languages_scroll'),
              physics: const BouncingScrollPhysics(),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _orderedLanguages.length; i++)
                    _LangChip(
                      key: Key('onboarding_lang_pill_${_orderedLanguages[i].code}'),
                      label: _orderedLanguages[i].nativeName,
                      bg: palette[i % palette.length].bg,
                      fg: palette[i % palette.length].fg,
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${_orderedLanguages.length} supported languages',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark
                ? SvaramTheme.darkTextSecondary
                : SvaramTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _LangChip extends StatelessWidget {
  const _LangChip({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: fg.withValues(alpha: 0.22)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _EverywhereIllustration extends StatelessWidget {
  const _EverywhereIllustration();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 190,
      height: 170,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 148,
            height: 164,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? SvaramTheme.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 6,
                  decoration: BoxDecoration(
                    color: SvaramTheme.borderNeutral,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 54,
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? SvaramTheme.darkBackground
                        : SvaramTheme.backgroundNeutral,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Typing…',
                    style: TextStyle(fontSize: 11, color: SvaramTheme.textSecondary),
                  ),
                ),
                const Spacer(),
                Container(
                  height: 28,
                  decoration: BoxDecoration(
                    color: isDark
                        ? SvaramTheme.darkBackground
                        : const Color(0xFFECECEE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 4,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: SvaramTheme.primaryBlue.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/swaram_logo.png',
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
