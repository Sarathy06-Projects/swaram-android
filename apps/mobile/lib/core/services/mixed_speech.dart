import '../constants/languages.dart';
import 'output_script_formatter.dart';
import 'english_spellings.dart';

/// Work on the original script before romanization removes the distinction
/// between an English word and a local word written in Latin letters.
class MixedSpeech {
  MixedSpeech(this.text, this.languages, this.englishWords);

  final String text;
  final List<String> languages;
  final Set<String> englishWords;

  static final _word = RegExp(r'[\p{L}\p{M}\u200C\u200D]+', unicode: true);
  // Match whole tokens, including their combining marks, numbers and joiners.
  static final _token =
      RegExp(r'[\p{L}\p{M}\p{N}_\u200C\u200D]+', unicode: true);
  static final _latin = RegExp(r'^[a-zA-Z]{2,}$');
  static final _otherScript = RegExp(
      r'[\u0370-\u052F\u0590-\u0FFF\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]');

  static MixedSpeech prepare(
    String raw,
    SpeechLanguageSnapshot config,
    Iterable<String> detected,
    Set<String> taggedEnglish,
  ) {
    final codes = <String>{
      for (final code in detected)
        if (code.isNotEmpty && code != 'multi')
          findSpeechLanguage(code)?.code ?? code,
    };
    final words = {...taggedEnglish};
    // Keep language metadata independent of local spelling corrections.
    final selected = config.recognitionLanguages;
    if ((config.mixEnglish ||
            selected.isEmpty ||
            config.requestLanguage != null) &&
        (codes.length <= 1 || codes.contains('en')) &&
        _otherScript.hasMatch(raw)) {
      for (final match in _word.allMatches(raw)) {
        final token = match[0]!;
        if (_latin.hasMatch(token) &&
            !const {'am', 'pm'}.contains(token.toLowerCase())) {
          words.add(token.toLowerCase());
        }
      }
      if (words.isNotEmpty) codes.add('en');
    }
    if (codes.remove('en')) codes.add('en');
    var display = raw;
    if (config.mixEnglish && selected.contains('ta')) {
      final pair = config.isTamilEnglishPair;
      // A common mishearing of "meeting" is ambiguous outside this phrase.
      if (pair) {
        display = display.replaceAllMapped(
          RegExp(
              r'(^|[^\p{L}\p{M}\p{N}_])(மார்னிங்|மோர்னிங்|morning)([ \t]+)மீட்டின்(?=$|[^\p{L}\p{M}\p{N}_])',
              unicode: true,
              caseSensitive: false),
          (m) => '${m[1]}${m[2]}${m[3]}மீட்டிங்',
        );
      }
      display = display.replaceAllMapped(_token, (match) {
        final token = match[0]!;
        final exact = tamilEnglishSpellings[token];
        if (exact != null) {
          words.add(exact.toLowerCase());
          return exact;
        }
        if (!pair) return token;
        // Split only known Tamil endings of a known loanword. A vowel
        // sign may replace the stem's final pulli (e.g. ஆபீஸில்).
        for (final ending in tamilEndings.entries) {
          if (!token.endsWith(ending.key)) continue;
          final stem = token.substring(0, token.length - ending.key.length);
          final english =
              tamilEnglishSpellings[stem] ?? tamilEnglishSpellings['${stem}்'];
          if (english == null) continue;
          words.add(english.toLowerCase());
          return '$english-${ending.value}';
        }
        return token;
      });
    }
    return MixedSpeech(
        OutputScriptFormatter.format(display, config), codes.toList(), words);
  }
}
