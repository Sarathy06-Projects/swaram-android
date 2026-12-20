import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart';
import '../usage/usage_controller.dart';
import 'widget_bridge.dart';

const _backgrounds = {
  'ocean': ('Ocean', Color(0xff102750), Color(0xff1c497b)),
  'ink': ('Ink', Color(0xff151923), Color(0xff303a51)),
  'plum': ('Plum', Color(0xff351c49), Color(0xff573165)),
};

const _accents = {
  'sky': ('Sky', Color(0xffa9dcff)),
  'mint': ('Mint', Color(0xffa8eacd)),
  'peach': ('Peach', Color(0xffffd0ab)),
  'lilac': ('Lilac', Color(0xffddceff)),
};

class WidgetSettingsScreen extends ConsumerStatefulWidget {
  const WidgetSettingsScreen({super.key});

  @override
  ConsumerState<WidgetSettingsScreen> createState() => _WidgetSettingsState();
}

class _WidgetSettingsState extends ConsumerState<WidgetSettingsScreen> {
  final _bridge = const WidgetBridge();
  String _background = 'ocean';
  String _accent = 'sky';
  bool _ready = false;
  bool _saving = false;
  bool _pinning = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final theme = await _bridge.getTheme();
      if (!mounted) return;
      setState(() {
        final background = theme['background'];
        final accent = theme['accent'];
        if (_backgrounds.containsKey(background)) _background = background!;
        if (_accents.containsKey(accent)) _accent = accent!;
        _ready = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Widget settings could not be loaded.');
      }
    }
  }

  Future<void> _saveTheme(String background, String accent) async {
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await _bridge.setTheme(background, accent);
      if (!mounted) return;
      setState(() {
        _background = background;
        _accent = accent;
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'Theme could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pinWidget() async {
    setState(() {
      _pinning = true;
      _message = null;
    });
    try {
      final requested = await _bridge.pin();
      if (mounted && !requested) {
        setState(() => _message =
            'Touch and hold your Android home screen, then choose Widgets and Swaram Dictation.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not open the widget picker.');
      }
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usage = ref.watch(usageSummaryProvider).valueOrNull;
    final (_, start, end) = _backgrounds[_background]!;
    final (_, accent) = _accents[_accent]!;
    final canEdit = _ready && !_saving;

    return SvaramAmbientScaffold(
      backgroundColor: menuBackground,
      appBar: AppBar(title: const Text('Widget settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Text('Home screen preview', style: menuText(15, FontWeight.w700)),
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 390),
                child: _WidgetPreview(
                  gradientColors: [start, end],
                  accent: accent,
                  usage: usage,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Background', style: menuText(15, FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in _backgrounds.entries)
                  _ThemeChoice(
                    label: item.value.$1,
                    color: item.value.$2,
                    selected: _background == item.key,
                    onSelect:
                        canEdit ? () => _saveTheme(item.key, _accent) : null,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Button color', style: menuText(15, FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in _accents.entries)
                  _ThemeChoice(
                    label: item.value.$1,
                    color: item.value.$2,
                    selected: _accent == item.key,
                    onSelect: canEdit
                        ? () => _saveTheme(_background, item.key)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: canEdit && !_pinning ? _pinWidget : null,
              icon: const Icon(Icons.add_to_home_screen_outlined),
              label: const Text('Add to home screen'),
            ),
            if (_message case final message?) ...[
              const SizedBox(height: 10),
              Semantics(liveRegion: true, child: Text(message)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.label,
    required this.color,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        avatar: CircleAvatar(backgroundColor: color),
        showCheckmark: false,
        selected: selected,
        onSelected: onSelect == null ? null : (_) => onSelect!(),
      );
}

class _WidgetPreview extends StatelessWidget {
  const _WidgetPreview({
    required this.gradientColors,
    required this.accent,
    required this.usage,
  });

  final List<Color> gradientColors;
  final Color accent;
  final UsageSummaryModel? usage;

  String _duration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    if (hours > 0) return '${hours}h ${minutes % 60}m';
    if (minutes == 0) return '${remainder}s';
    if (remainder == 0) return '${minutes}m';
    return '${minutes}m ${remainder}s';
  }

  @override
  Widget build(BuildContext context) {
    final summary = usage;
    final label = summary == null
        ? 'Open Swaram to sync usage'
        : '${_duration(summary.remainingSeconds)} left of ${_duration(summary.allocatedSeconds)}';
    const buttonInk = Color(0xff102138);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Image.asset('assets/images/swaram_logo_nobg.png',
                    width: 24, height: 24, excludeFromSemantics: true),
                const SizedBox(width: 5),
                Text('Swaram',
                    style: menuText(16, FontWeight.w700, color: Colors.white)),
              ],
            ),
            const SizedBox(height: 5),
            Text(label,
                style: menuText(13, FontWeight.w500,
                    color: const Color(0xffe3ecfa))),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: summary?.remainingRatio ?? 0,
              color: const Color(0xffdaeaff),
              backgroundColor: const Color(0x477e9cbf),
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.mic_none_rounded,
                      color: buttonInk, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Start recording',
                        style: menuText(15, FontWeight.w700, color: buttonInk)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
