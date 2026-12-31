import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Artwork exported from the supplied 402 × 874 Figma frames.
/// Controls, headings, progress and the original wave remain native Flutter.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;
  static const titles = [
    'Stop typing.\nStart talking.',
    'Effortless voice\ntyping across apps.',
    '55+ Languages\nSupported',
    'Float anywhere.\nSpeak anytime.',
  ];
  static const descriptions = [
    'Swaram turns spoken reminders into punctuated English text.',
    'Dictate messages, emails and notes alongside your existing Android keyboard.',
    'Choose your languages, including Tamil, Telugu, Hindi, Kannada and Malayalam.',
    'Use the floating microphone in supported apps to dictate your messages.',
  ];
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _move(int next) {
    if (next >= titles.length) {
      context.go('/sign-in');
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(next,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            _page == 0 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: const Color(0xffeae2fd),
          body: SafeArea(
            child: PageView.builder(
              controller: _pages,
              itemCount: titles.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Center(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox(
                    width: 402,
                    height: 874,
                    child: Stack(children: [
                      Positioned.fill(
                          child: Semantics(
                        image: true,
                        label: descriptions[i],
                        child: Image.asset(
                            'assets/images/onboarding/step-${i + 1}.webp',
                            fit: BoxFit.fill,
                            excludeFromSemantics: true),
                      )),
                      Positioned(
                          left: i == 0
                              ? 26
                              : i == 1
                                  ? 31
                                  : i == 2
                                      ? 32
                                      : 27,
                          top: i == 1
                              ? 103
                              : i == 2
                                  ? 104
                                  : 105,
                          width: 350,
                          child: Text(titles[i],
                              key: ValueKey('onboarding_title_${i + 1}'),
                              style: TextStyle(
                                  fontFamily: 'DMSerifText',
                                  fontSize: 37.6,
                                  height: 1.2234,
                                  color: (i == 0 || i == 2)
                                      ? Colors.white
                                      : Colors.black))),
                      if (i == 0)
                        Positioned(
                            left: 169.4,
                            top: 544,
                            width: 52,
                            height: 24,
                            child: TickerMode(
                                enabled: _page == 0,
                                child: const FittedBox(child: _SpeechWave()))),
                      Positioned(
                          left: 22,
                          right: 22,
                          top: 22,
                          child: Semantics(
                              label: 'Onboarding step ${i + 1} of 4',
                              child: Row(children: [
                                for (var n = 0; n < 4; n++)
                                  Expanded(
                                      child: Container(
                                          height: 4,
                                          margin: EdgeInsets.only(
                                              right: n == 3 ? 0 : 8),
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              color: n <= i
                                                  ? (i == 0
                                                      ? Colors.white
                                                      : Colors.black)
                                                  : const Color(0x22000000))))
                              ]))),
                      Positioned(
                          left: 22,
                          right: 22,
                          top: 38,
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                if (i > 0)
                                  IconButton(
                                      tooltip: 'Back',
                                      onPressed: () => _move(i - 1),
                                      style: IconButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          minimumSize: const Size(36, 36)),
                                      icon: const Icon(Icons.chevron_left,
                                          size: 20, color: Colors.black))
                                else
                                  const SizedBox(width: 36, height: 36),
                                TextButton(
                                    onPressed: () => _move(4),
                                    style: TextButton.styleFrom(
                                        backgroundColor:
                                            Colors.white.withValues(alpha: .8),
                                        foregroundColor:
                                            const Color(0xff4b5063),
                                        minimumSize: const Size(50, 32),
                                        textStyle: const TextStyle(
                                            fontFamily: 'PlusJakartaSans',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600)),
                                    child: const Text('Skip'))
                              ])),
                      Positioned(
                          left: 22,
                          right: 22,
                          bottom: 27,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Semantics(
                                label: 'Page ${i + 1} of 4',
                                child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      for (var n = 0; n < 4; n++)
                                        Container(
                                            margin: const EdgeInsets.symmetric(
                                                horizontal: 4),
                                            width: n == i ? 24 : 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                                color: Colors.black,
                                                borderRadius:
                                                    BorderRadius.circular(8)))
                                    ])),
                            const SizedBox(height: 16),
                            SizedBox(
                                height: 48,
                                width: double.infinity,
                                child: FilledButton(
                                    onPressed: () => _move(i + 1),
                                    style: FilledButton.styleFrom(
                                        backgroundColor: Colors.black,
                                        foregroundColor: Colors.white,
                                        textStyle: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500),
                                        shape: const StadiumBorder()),
                                    child: Text('Next',
                                        style: const TextStyle(
                                            color: Colors.white))))
                          ])),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _SpeechWave extends StatefulWidget {
  const _SpeechWave();

  @override
  State<_SpeechWave> createState() => _SpeechWaveState();
}

class _SpeechWaveState extends State<_SpeechWave>
    with SingleTickerProviderStateMixin {
  late final _cycle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _cycle.reset();
    } else if (!_cycle.isAnimating) {
      _cycle.repeat();
    }
  }

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: 56,
          height: 24,
          child: AnimatedBuilder(
            animation: _cycle,
            builder: (context, _) {
              // Whole cycles loop seamlessly. A slower envelope gives each phrase a pause.
              final phase = _cycle.value * 2 * math.pi;
              final envelope = 0.74 + 0.26 * math.cos(3 * phase);
              return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (int i = 0; i < 7; i++)
                      Container(
                        key: ValueKey('speech_bar_$i'),
                        width: 4,
                        height: 4 +
                            (20 - 3.5 * (i - 3).abs()) *
                                envelope *
                                (0.59 +
                                    0.26 * math.sin(9 * phase - i * 1.25) +
                                    0.15 * math.cos(14 * phase + i * 0.8)),
                        decoration: BoxDecoration(
                          color:
                              i == 0 || i == 6 ? Colors.white54 : Colors.white,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ]);
            },
          ),
        ),
      );
}
