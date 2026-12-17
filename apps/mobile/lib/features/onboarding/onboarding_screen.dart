import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _move(int target) {
    if (target == 3) {
      context.go('/sign-in');
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(target);
    } else {
      _pages.animateToPage(target,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return SvaramAmbientScaffold(
        backgroundColor:
            context.menuDark ? SvaramTheme.darkBackground : menuBackground,
        body: SafeArea(
            top: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: LayoutBuilder(builder: (context, box) {
                      final compact = box.maxHeight < 670;
                      return Padding(
                          padding:
                              EdgeInsets.symmetric(vertical: compact ? 6 : 20),
                          child: Column(children: [
                            Semantics(
                                label: 'Step ${_page + 1} of 3',
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 20),
                                    child: Row(children: [
                                      for (int i = 0; i < 3; i++) ...[
                                        if (i > 0) const SizedBox(width: 8),
                                        Expanded(
                                            child: AnimatedContainer(
                                                duration: motion,
                                                height: 4,
                                                decoration: BoxDecoration(
                                                    color: i <= _page
                                                        ? context.ink
                                                        : context.ink
                                                            .withValues(
                                                                alpha: 0.15),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4)))),
                                      ]
                                    ]))),
                            Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 4),
                                child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      if (_page > 0 ||
                                          GoRouter.maybeOf(context)?.canPop() ==
                                              true)
                                        IconButton(
                                            tooltip: 'Back',
                                            onPressed: () => _page > 0
                                                ? _move(_page - 1)
                                                : context.pop(),
                                            icon: Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: context.surface,
                                                    border: Border.all(
                                                        color: context.line)),
                                                child: Icon(
                                                    LucideIcons.chevronLeft,
                                                    size: 16,
                                                    color: context.ink)))
                                      else
                                        const SizedBox.shrink(),
                                      TextButton(
                                          onPressed: () => _move(3),
                                          style: TextButton.styleFrom(
                                              foregroundColor: context.muted,
                                              backgroundColor: context.surface,
                                              minimumSize: const Size(50, 32),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 12),
                                              textStyle: menuText(
                                                  12, FontWeight.w600)),
                                          child: const Text('Skip')),
                                    ])),
                            Expanded(
                                child: PageView(
                                    controller: _pages,
                                    onPageChanged: (i) =>
                                        setState(() => _page = i),
                                    children: [
                                  _Slide(
                                      title: 'Speak instead of type.',
                                      description:
                                          'Turn natural speech into clean, punctuated text across your favorite Android apps.',
                                      art: TickerMode(
                                          enabled: _page == 0,
                                          child: const _Speech())),
                                  _Slide(
                                      title: 'Your languages.\nOne voice.',
                                      description:
                                          'Speak naturally in multiple languages, even when switching between them.',
                                      art: _Languages(active: _page == 1)),
                                  const _Slide(
                                      title: 'Ready wherever\nyou type.',
                                      description:
                                          'Tap the floating mic bubble to dictate into any field across your Android apps.',
                                      art: _Messages()),
                                ])),
                            Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (int i = 0; i < 3; i++)
                                    AnimatedContainer(
                                        duration: motion,
                                        curve: Curves.easeOutCubic,
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 4),
                                        width: i == _page ? 24 : 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            color: i == _page
                                                ? context.ink
                                                : context.menuDark
                                                    ? context.line
                                                    : const Color(0xffeae6df)))
                                ]),
                            SizedBox(height: compact ? 8 : 16),
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 18),
                                child: FilledButton(
                                    onPressed: () => _move(_page + 1),
                                    style: menuButton(context).copyWith(
                                        textStyle: WidgetStatePropertyAll(
                                            menuText(14, FontWeight.w600))),
                                    child: const Text('Next')))
                          ]));
                    })))));
  }
}

class _Slide extends StatelessWidget {
  const _Slide(
      {required this.title, required this.description, required this.art});
  final String title, description;
  final Widget art;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final height = (box.maxHeight - 190).clamp(235.0, 430.0);
        return SingleChildScrollView(
            primary: false,
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                          height: height,
                          width: box.maxWidth,
                          child: art is _Languages
                              ? art
                              : ExcludeSemantics(
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: SizedBox(
                                          width: 350,
                                          child: MediaQuery.withNoTextScaling(
                                              child: art))))),
                      const SizedBox(height: 14),
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Text(title,
                              textAlign: TextAlign.center,
                              style: menuText(28, FontWeight.w700,
                                  family: 'DMSans',
                                  height: 1.2,
                                  color: context.ink))),
                      const SizedBox(height: 6),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          child: Text(description,
                              textAlign: TextAlign.center,
                              style: menuText(14, FontWeight.w500,
                                  color: context.muted))),
                    ])));
      });
}

class _Languages extends StatefulWidget {
  const _Languages({required this.active});
  final bool active;
  @override
  State<_Languages> createState() => _LanguagesState();
}

class _LanguagesState extends State<_Languages>
    with SingleTickerProviderStateMixin {
  late final _motion =
      AnimationController(vsync: this, duration: const Duration(seconds: 65));
  bool _paused = false;

  // Seed each row with the languages in the artwork, then distribute the rest.
  static final _rows = () {
    final remaining = {
      for (final lang in kSpeechLanguages) lang.code: lang.nativeName
    };
    final rows = [
      'en ta hi es',
      'te kn ml bn',
      'mr gu pa ur',
      'ja Tanglish ko zh',
      'fr de ar it',
      'pt th tr vi',
      'nl pl ru',
    ]
        .map((line) => <(String, String)>[
              for (final code in line.split(' '))
                if (code == 'Tanglish')
                  (code, code)
                else if (remaining.containsKey(code))
                  (code, remaining.remove(code)!),
            ])
        .toList();
    rows.last.add(('ta-English', 'Tamil'));
    int i = 0;
    for (final entry in remaining.entries) {
      rows[i++ % rows.length].add((entry.key, entry.value));
    }
    return rows;
  }();

  void _sync() {
    final run = widget.active &&
        !_paused &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (run && !_motion.isAnimating) _motion.repeat();
    if (!run && _motion.isAnimating) _motion.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Languages old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _paused = !_paused);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
        label: '${kSpeechLanguages.length} supported languages',
        hint: reduced
            ? null
            : _paused
                ? 'Resume scrolling'
                : 'Pause scrolling',
        excludeSemantics: true,
        onTap: reduced ? null : _toggle,
        child: GestureDetector(
            key: const Key('onboarding_languages_scroll'),
            behavior: HitTestBehavior.opaque,
            onTap: reduced ? null : _toggle,
            child: Center(child: MediaQuery.withNoTextScaling(
                child: LayoutBuilder(builder: (context, box) {
              final height = (box.maxHeight / 7).clamp(32.0, 50.0);
              return Column(mainAxisSize: MainAxisSize.min, children: [
                for (int row = 0; row < _rows.length; row++)
                  SizedBox(
                      height: height,
                      child: Flow(delegate: _Ribbon(_motion, row), children: [
                        for (final (i, entry) in _rows[row].indexed)
                          _LanguageChip(
                              key: Key('onboarding_lang_pill_${entry.$1}'),
                              text: entry.$2,
                              highlight:
                                  entry.$1 == 'en' || entry.$1 == 'Tanglish',
                              colorIndex: (row * 3 + i) % 5,
                              height: height - 8)
                      ]))
              ]);
            })))));
  }
}

// Move only the painted chips. Each wraps while fully outside the viewport.
class _Ribbon extends FlowDelegate {
  _Ribbon(this.animation, this.row) : super(repaint: animation);
  final Animation<double> animation;
  final int row;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(maxHeight: constraints.maxHeight);
  @override
  void paintChildren(FlowPaintingContext context) {
    double width = 0;
    for (int i = 0; i < context.childCount; i++) {
      width += context.getChildSize(i)!.width + 8;
    }
    double x =
        14 + (row * 13 % 30) + (row.isEven ? -1 : 1) * width * animation.value;
    for (int i = 0; i < context.childCount; i++) {
      final size = context.getChildSize(i)!;
      final left = (x + size.width) % width - size.width;
      if (left < context.size.width) {
        context.paintChild(i,
            transform: Matrix4.translationValues(
                left, (context.size.height - size.height) / 2, 0));
      }
      x += size.width + 8;
    }
  }

  @override
  bool shouldRepaint(_Ribbon old) =>
      row != old.row || animation != old.animation;
}

class _LanguageChip extends StatelessWidget {
  const _LanguageChip(
      {super.key,
      required this.text,
      required this.highlight,
      required this.colorIndex,
      required this.height});
  final String text;
  final bool highlight;
  final int colorIndex;
  final double height;
  @override
  Widget build(BuildContext context) {
    final tone = [
      MenuTone.purple,
      MenuTone.gold,
      MenuTone.blue,
      null,
      MenuTone.green
    ][colorIndex];
    return Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: highlight
                ? menuInk
                : tone?.background ?? const Color(0xffffe4e6),
            border: Border.all(color: Colors.white),
            borderRadius: BorderRadius.circular(30)),
        child: Text(text,
            maxLines: 1,
            style: menuText(height < 32 ? 12 : 14, FontWeight.w700,
                color: highlight
                    ? Colors.white
                    : tone?.foreground ?? const Color(0xff701322))));
  }
}

const _shadow =
    BoxShadow(color: Color(0x190f172a), blurRadius: 12, offset: Offset(0, 7));

class _PreviewCard extends StatelessWidget {
  const _PreviewCard(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28), boxShadow: const [_shadow]),
      child: MenuCard(radius: 28, padding: 16, child: child));
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.tone, [this.icon]);
  final String label;
  final MenuTone tone;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
      padding:
          EdgeInsets.symmetric(horizontal: 12, vertical: icon == null ? 8 : 5),
      decoration: BoxDecoration(
          color: tone.background,
          border: Border.all(color: Colors.white),
          borderRadius: BorderRadius.circular(28)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: tone.foreground),
          const SizedBox(width: 5)
        ],
        Flexible(
            child: Text(label,
                style: menuText(12, FontWeight.w600, color: tone.foreground)))
      ]));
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

class _Speech extends StatelessWidget {
  const _Speech();
  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
                color: MenuTone.purple.background,
                border: Border.all(color: Colors.white),
                borderRadius: BorderRadius.circular(32)),
            child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                decoration: BoxDecoration(
                    color: menuInk,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: const [_shadow]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const CircleAvatar(
                      radius: 14,
                      backgroundColor: menuBlue,
                      child:
                          Icon(LucideIcons.mic, color: Colors.white, size: 14)),
                  const SizedBox(width: 12),
                  const _SpeechWave(),
                  const SizedBox(width: 10),
                  const Text('0:04',
                      style: TextStyle(
                          fontFamily: 'Rubik',
                          color: Colors.white,
                          fontSize: 11))
                ]))),
        const SizedBox(height: 12),
        _PreviewCard(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(LucideIcons.sparkles, size: 14, color: context.action),
            const SizedBox(width: 4),
            Text('Swaram Output',
                style: menuText(12, FontWeight.w600, color: context.action)),
            const Spacer(),
            Flexible(
                child: Text('English (IN)',
                    style: menuText(12, FontWeight.w600, color: context.muted)))
          ]),
          const SizedBox(height: 6),
          Text('“Send the updated notes to Sarathy by 5\u00a0PM.”',
              style: menuText(16, FontWeight.w500,
                  color: context.ink, height: 1.45))
        ])),
        const SizedBox(height: 12),
        const Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _Badge(
                  'Auto-punctuated', MenuTone.gold, LucideIcons.wandSparkles),
              _Badge('Instant', MenuTone.green, LucideIcons.zap),
              _Badge('Ready to copy', MenuTone.blue, LucideIcons.circleCheck)
            ])
      ]);
}

class _Messages extends StatelessWidget {
  const _Messages();
  @override
  Widget build(BuildContext context) {
    final style = menuText(14, FontWeight.w500, color: context.ink);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      const Wrap(spacing: 5, children: [
        _Badge('WhatsApp', MenuTone.green),
        _Badge('Gmail', MenuTone.gold),
        _Badge('Slack', MenuTone.purple),
        _Badge('Notes', MenuTone.gold)
      ]),
      const SizedBox(height: 12),
      Stack(clipBehavior: Clip.none, children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PreviewCard(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                    radius: 16,
                    backgroundColor: MenuTone.blue.background,
                    child: Text('S',
                        style: menuText(12, FontWeight.w700,
                            color: MenuTone.blue.foreground))),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Shanmugam',
                      style: menuText(14, FontWeight.w700, color: context.ink)),
                  Text('Messages',
                      style:
                          menuText(12, FontWeight.w600, color: context.muted))
                ])
              ]),
              Divider(color: context.line, height: 20),
              Container(
                  width: 242,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color: context.subtle,
                      borderRadius: BorderRadius.circular(24)),
                  child: Text('Can you send the project update before 4?',
                      style: style)),
              const SizedBox(height: 12),
              Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: context.menuDark
                          ? context.line
                          : MenuTone.gray.background,
                      borderRadius: BorderRadius.circular(24)),
                  child: Row(children: [
                    Icon(LucideIcons.mic, color: context.action, size: 16),
                    const SizedBox(width: 10),
                    Expanded(
                        child:
                            Text('Sure, sharing the deck\nnow…', style: style))
                  ]))
            ]))),
        Positioned(
            right: 6,
            bottom: -14,
            child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                    color: menuInk,
                    shape: BoxShape.circle,
                    border: Border.all(width: 6, color: SvaramTheme.infoBlue),
                    boxShadow: const [_shadow]),
                child: Image.asset('assets/images/swaram_logo.png',
                    fit: BoxFit.contain)))
      ]),
      const SizedBox(height: 18),
      const _Badge(
          'Tap bubble · Drag anywhere', MenuTone.blue, LucideIcons.pointer)
    ]);
  }
}
