import 'package:flutter/material.dart';
import '../../core/constants/languages.dart';

class MixedTranscriptPreview extends StatelessWidget {
  const MixedTranscriptPreview({
    super.key,
    required this.text,
    required this.languages,
    required this.englishWords,
    required this.onEdit,
  });

  final String text;
  final List<String> languages;
  final Set<String> englishWords;
  final VoidCallback onEdit;

  static final _tokens = RegExp(
    r'\b\d{1,2}(?::\d{2})?\s*[ap]\.?m\.?(?=\s|$|[,.!?])[,!?]?|\S+',
    caseSensitive: false,
  );
  static final _number = RegExp(r'^\d');
  static final _edges = RegExp(r'^[^a-z]+|[^a-z]+$');

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final names = languages
        .map((code) =>
            findSpeechLanguage(code)?.englishName ?? code.toUpperCase())
        .toSet()
        .join(' + ');
    var englishIndex = 0;
    Widget pill(String token) {
      final numeric = _number.hasMatch(token);
      final english =
          englishWords.contains(token.toLowerCase().replaceAll(_edges, ''));
      final Color? accent = numeric
          ? (dark ? const Color(0xffc8acff) : const Color(0xff4820bc))
          : !english
              ? null
              : englishIndex++ % 2 == 0
                  ? (dark ? const Color(0xffffbc8e) : const Color(0xff88360f))
                  : (dark ? const Color(0xff9eccff) : const Color(0xff164a84));
      return DecoratedBox(
        decoration: BoxDecoration(
          color: accent?.withValues(alpha: dark ? .17 : .09) ??
              (dark ? const Color(0xff30303a) : Colors.white),
          border: Border.all(
              color: accent?.withValues(alpha: .08) ??
                  Theme.of(context).dividerColor.withValues(alpha: .17)),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Text(token,
              style: TextStyle(
                  color: accent, fontSize: 17, fontWeight: FontWeight.w500)),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        children: [
          Semantics(
            label: text,
            button: true,
            hint: 'Edit transcript',
            excludeSemantics: true,
            onTap: onEdit,
            child: GestureDetector(
              onTap: onEdit,
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: dark
                        ? const [
                            Color(0xff282338),
                            Color(0xff35282a),
                            Color(0xff212a38)
                          ]
                        : const [
                            Color(0xfff2effc),
                            Color(0xffffe9e0),
                            Color(0xffedf5ff)
                          ],
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 7,
                  runSpacing: 9,
                  children:
                      _tokens.allMatches(text).map((m) => pill(m[0]!)).toList(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.translate_rounded,
                  size: 18, color: Color(0xff8270ff)),
              const SizedBox(width: 7),
              Flexible(
                  child: Text('$names detected', textAlign: TextAlign.center)),
            ],
          ),
        ],
      ),
    );
  }
}
