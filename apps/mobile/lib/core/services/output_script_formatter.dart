import '../constants/languages.dart';
import 'english_spellings.dart';

/// Session-locked speech preference snapshot captured when recording begins
/// so mid-session setting updates apply cleanly to subsequent recordings.
class SpeechLanguageSnapshot {
  const SpeechLanguageSnapshot({
    this.recognitionMode = 'fixed',
    this.preferredLanguage = 'en',
    this.writingStyle = 'native',
    this.perLanguageWritingPreferences = const {
      'ta': 'native',
      'te': 'native',
      'kn': 'native',
      'ml': 'native',
      'hi': 'native',
    },
    this.preferredLanguageHints = const ['en'],
    this.autoPunctuation = true,
    this.autoCapitalization = true,
    this.codeSwitchEnglish = true,
    this.indianEnglishAccent = false,
    this.customKeyterms = const [],
  });

  final String recognitionMode;
  final String? preferredLanguage;
  final String writingStyle;
  final Map<String, String> perLanguageWritingPreferences;
  final List<String> preferredLanguageHints;
  final bool autoPunctuation;
  final bool autoCapitalization;
  final bool codeSwitchEnglish;
  final bool indianEnglishAccent;
  final List<String> customKeyterms;

  // Empty hints mean automatic detection. English is an explicit hint.
  List<String> get recognitionLanguages => recognitionMode == 'auto'
      ? preferredLanguageHints.toSet().toList(growable: false)
      : [if (preferredLanguage != null) preferredLanguage!];

  String? get requestLanguage =>
      recognitionMode == 'fixed' ? preferredLanguage : null;

  // Reject stale API grants before sending any audio. Never treat the
  // language tags in a successful response as restrictions.
  bool matchesGrant(String url) {
    final query = Uri.tryParse(url)?.queryParametersAll;
    if (query == null) return false;
    bool matches(String key, List<String> expected) {
      final values = query[key] ?? const <String>[];
      return values.length == expected.length &&
          values.toSet().containsAll(expected);
    }

    final primary = requestLanguage;
    final expected =
        primary == 'en' && indianEnglishAccent ? 'en-IN' : primary ?? 'multi';
    return matches('model', ['nova-3']) &&
        matches('language', [expected]) &&
        matches('language_hint', primary == null ? recognitionLanguages : []) &&
        !query.containsKey('version');
  }

  bool get isTamilEnglishPair =>
      recognitionMode == 'auto' &&
      recognitionLanguages.length == 2 &&
      recognitionLanguages.contains('ta') &&
      recognitionLanguages.contains('en');

  List<String> get recognitionKeyterms => isTamilEnglishPair
      ? sanitizeCustomKeyterms([...customKeyterms, ...tamilEnglishPrompts])
      : customKeyterms;

  bool get mixEnglish =>
      recognitionLanguages.contains('en') &&
      recognitionLanguages.any((c) => c != 'en');

  String effectiveWritingStyleFor(String? languageCode) {
    final cap = findSpeechLanguage(languageCode);
    if (cap != null && !cap.supportsWritingStyle) return 'native';
    if (languageCode != null &&
        perLanguageWritingPreferences.containsKey(languageCode)) {
      return perLanguageWritingPreferences[languageCode] ?? writingStyle;
    }
    if (recognitionMode == 'fixed' && preferredLanguage != null) {
      return perLanguageWritingPreferences[preferredLanguage] ?? writingStyle;
    }
    return writingStyle;
  }
}

class _ScriptTable {
  const _ScriptTable({
    required this.start,
    required this.end,
    required this.code,
    required this.virama,
    this.anusvara = -1,
    this.visarga = -1,
    this.chandrabindu = -1,
    this.nukta = -1,
    required this.independentVowels,
    required this.matras,
    required this.consonants,
    this.extras = const {},
  });

  final int start;
  final int end;
  final String code;
  final int virama;
  final int anusvara;
  final int visarga;
  final int chandrabindu;
  final int nukta;
  final Map<int, String> independentVowels;
  final Map<int, String> matras;
  final Map<int, String> consonants;
  final Map<int, String> extras;
}

/// Deterministic Unicode Indic-to-Latin transliterator and transcript formatter.
/// - Never translates into English.
/// - Preserves English ASCII words, numbers, and punctuation intact.
/// - Supports Hindi (Devanagari), Tamil, Telugu, Kannada, and Malayalam.
class OutputScriptFormatter {
  OutputScriptFormatter._();

  static const _devanagari = _ScriptTable(
    start: 0x0900,
    end: 0x097F,
    code: 'hi',
    virama: 0x094D,
    anusvara: 0x0902,
    visarga: 0x0903,
    chandrabindu: 0x0901,
    nukta: 0x093C,
    independentVowels: {
      0x0904: 'a',
      0x0905: 'a',
      0x0906: 'aa',
      0x0907: 'i',
      0x0908: 'ee',
      0x0909: 'u',
      0x090A: 'oo',
      0x090B: 'ri',
      0x090D: 'e',
      0x090E: 'e',
      0x0912: 'o',
      0x0972: 'a',
      0x090F: 'e',
      0x0910: 'ai',
      0x0911: 'o',
      0x0913: 'o',
      0x0914: 'au',
    },
    matras: {
      0x093E: 'aa',
      0x093F: 'i',
      0x0940: 'ee',
      0x0941: 'u',
      0x0942: 'oo',
      0x0943: 'ri',
      0x0945: 'e',
      0x0946: 'e',
      0x094A: 'o',
      0x094E: 'e',
      0x0947: 'e',
      0x0948: 'ai',
      0x0949: 'o',
      0x094B: 'o',
      0x094C: 'au',
    },
    consonants: {
      0x0915: 'k',
      0x0916: 'kh',
      0x0917: 'g',
      0x0918: 'gh',
      0x0919: 'ng',
      0x091A: 'ch',
      0x091B: 'chh',
      0x091C: 'j',
      0x091D: 'jh',
      0x091E: 'ny',
      0x091F: 't',
      0x0920: 'th',
      0x0921: 'd',
      0x0922: 'dh',
      0x0923: 'n',
      0x0924: 't',
      0x0925: 'th',
      0x0926: 'd',
      0x0927: 'dh',
      0x0928: 'n',
      0x0929: 'n',
      0x092A: 'p',
      0x092B: 'ph',
      0x092C: 'b',
      0x092D: 'bh',
      0x092E: 'm',
      0x092F: 'y',
      0x0930: 'r',
      0x0931: 'r',
      0x0932: 'l',
      0x0933: 'l',
      0x0934: 'l',
      0x0935: 'v',
      0x0936: 'sh',
      0x0937: 'sh',
      0x0938: 's',
      0x0939: 'h',
      0x0958: 'q',
      0x0959: 'kh',
      0x095A: 'gh',
      0x095B: 'z',
      0x095C: 'r',
      0x095D: 'rh',
      0x095E: 'f',
      0x095F: 'y',
    },
    extras: {
      0x0964: '.',
      0x0965: '.',
      0x0966: '0',
      0x0967: '1',
      0x0968: '2',
      0x0969: '3',
      0x096A: '4',
      0x096B: '5',
      0x096C: '6',
      0x096D: '7',
      0x096E: '8',
      0x096F: '9',
    },
  );

  static const _tamil = _ScriptTable(
    start: 0x0B80,
    end: 0x0BFF,
    code: 'ta',
    virama: 0x0BCD,
    visarga: 0x0B83,
    independentVowels: {
      0x0B85: 'a',
      0x0B86: 'aa',
      0x0B87: 'i',
      0x0B88: 'ee',
      0x0B89: 'u',
      0x0B8A: 'oo',
      0x0B8E: 'e',
      0x0B8F: 'ae',
      0x0B90: 'ai',
      0x0B92: 'o',
      0x0B93: 'oo',
      0x0B94: 'au',
    },
    matras: {
      0x0BBE: 'aa',
      0x0BBF: 'i',
      0x0BC0: 'ee',
      0x0BC1: 'u',
      0x0BC2: 'oo',
      0x0BC6: 'e',
      0x0BC7: 'ae',
      0x0BC8: 'ai',
      0x0BCA: 'o',
      0x0BCB: 'o',
      0x0BCC: 'au',
      0x0BD7: 'au',
    },
    consonants: {
      0x0B95: 'k',
      0x0B99: 'ng',
      0x0B9A: 's',
      0x0B9C: 'j',
      0x0B9E: 'nj',
      0x0B9F: 't',
      0x0BA3: 'n',
      0x0BA4: 'th',
      0x0BA8: 'n',
      0x0BA9: 'n',
      0x0BAA: 'p',
      0x0BAE: 'm',
      0x0BAF: 'y',
      0x0BB0: 'r',
      0x0BB1: 'r',
      0x0BB2: 'l',
      0x0BB3: 'l',
      0x0BB4: 'zh',
      0x0BB5: 'v',
      0x0BB6: 'sh',
      0x0BB7: 'sh',
      0x0BB8: 's',
      0x0BB9: 'h',
    },
    extras: {
      0x0BE6: '0',
      0x0BE7: '1',
      0x0BE8: '2',
      0x0BE9: '3',
      0x0BEA: '4',
      0x0BEB: '5',
      0x0BEC: '6',
      0x0BED: '7',
      0x0BEE: '8',
      0x0BEF: '9',
    },
  );

  static const _telugu = _ScriptTable(
    start: 0x0C00,
    end: 0x0C7F,
    code: 'te',
    virama: 0x0C4D,
    anusvara: 0x0C02,
    visarga: 0x0C03,
    chandrabindu: 0x0C01,
    independentVowels: {
      0x0C05: 'a',
      0x0C06: 'aa',
      0x0C07: 'i',
      0x0C08: 'ee',
      0x0C09: 'u',
      0x0C0A: 'oo',
      0x0C0B: 'ru',
      0x0C0E: 'e',
      0x0C0F: 'ee',
      0x0C10: 'ai',
      0x0C12: 'o',
      0x0C13: 'oo',
      0x0C14: 'au',
    },
    matras: {
      0x0C3E: 'aa',
      0x0C3F: 'i',
      0x0C40: 'ee',
      0x0C41: 'u',
      0x0C42: 'oo',
      0x0C43: 'ru',
      0x0C46: 'e',
      0x0C47: 'ee',
      0x0C48: 'ai',
      0x0C4A: 'o',
      0x0C4B: 'oo',
      0x0C4C: 'au',
    },
    consonants: {
      0x0C15: 'k',
      0x0C16: 'kh',
      0x0C17: 'g',
      0x0C18: 'gh',
      0x0C19: 'ng',
      0x0C1A: 'ch',
      0x0C1B: 'chh',
      0x0C1C: 'j',
      0x0C1D: 'jh',
      0x0C1E: 'ny',
      0x0C1F: 't',
      0x0C20: 'th',
      0x0C21: 'd',
      0x0C22: 'dh',
      0x0C23: 'n',
      0x0C24: 't',
      0x0C25: 'th',
      0x0C26: 'd',
      0x0C27: 'dh',
      0x0C28: 'n',
      0x0C2A: 'p',
      0x0C2B: 'ph',
      0x0C2C: 'b',
      0x0C2D: 'bh',
      0x0C2E: 'm',
      0x0C2F: 'y',
      0x0C30: 'r',
      0x0C31: 'r',
      0x0C32: 'l',
      0x0C33: 'l',
      0x0C34: 'zh',
      0x0C35: 'v',
      0x0C36: 'sh',
      0x0C37: 'sh',
      0x0C38: 's',
      0x0C39: 'h',
    },
    extras: {
      0x0C66: '0',
      0x0C67: '1',
      0x0C68: '2',
      0x0C69: '3',
      0x0C6A: '4',
      0x0C6B: '5',
      0x0C6C: '6',
      0x0C6D: '7',
      0x0C6E: '8',
      0x0C6F: '9',
    },
  );

  static const _kannada = _ScriptTable(
    start: 0x0C80,
    end: 0x0CFF,
    code: 'kn',
    virama: 0x0CCD,
    anusvara: 0x0C82,
    visarga: 0x0C83,
    independentVowels: {
      0x0C85: 'a',
      0x0C86: 'aa',
      0x0C87: 'i',
      0x0C88: 'ee',
      0x0C89: 'u',
      0x0C8A: 'oo',
      0x0C8B: 'ru',
      0x0C8E: 'e',
      0x0C8F: 'ee',
      0x0C90: 'ai',
      0x0C92: 'o',
      0x0C93: 'oo',
      0x0C94: 'au',
    },
    matras: {
      0x0CBE: 'aa',
      0x0CBF: 'i',
      0x0CC0: 'ee',
      0x0CC1: 'u',
      0x0CC2: 'oo',
      0x0CC3: 'ru',
      0x0CC6: 'e',
      0x0CC7: 'ee',
      0x0CC8: 'ai',
      0x0CCA: 'o',
      0x0CCB: 'oo',
      0x0CCC: 'au',
    },
    consonants: {
      0x0C95: 'k',
      0x0C96: 'kh',
      0x0C97: 'g',
      0x0C98: 'gh',
      0x0C99: 'ng',
      0x0C9A: 'ch',
      0x0C9B: 'chh',
      0x0C9C: 'j',
      0x0C9D: 'jh',
      0x0C9E: 'ny',
      0x0C9F: 't',
      0x0CA0: 'th',
      0x0CA1: 'd',
      0x0CA2: 'dh',
      0x0CA3: 'n',
      0x0CA4: 't',
      0x0CA5: 'th',
      0x0CA6: 'd',
      0x0CA7: 'dh',
      0x0CA8: 'n',
      0x0CAA: 'p',
      0x0CAB: 'ph',
      0x0CAC: 'b',
      0x0CAD: 'bh',
      0x0CAE: 'm',
      0x0CAF: 'y',
      0x0CB0: 'r',
      0x0CB1: 'r',
      0x0CB2: 'l',
      0x0CB3: 'l',
      0x0CB4: 'zh',
      0x0CB5: 'v',
      0x0CB6: 'sh',
      0x0CB7: 'sh',
      0x0CB8: 's',
      0x0CB9: 'h',
    },
    extras: {
      0x0CE6: '0',
      0x0CE7: '1',
      0x0CE8: '2',
      0x0CE9: '3',
      0x0CEA: '4',
      0x0CEB: '5',
      0x0CEC: '6',
      0x0CED: '7',
      0x0CEE: '8',
      0x0CEF: '9',
    },
  );

  static const _malayalam = _ScriptTable(
    start: 0x0D00,
    end: 0x0D7F,
    code: 'ml',
    virama: 0x0D4D,
    anusvara: 0x0D02,
    visarga: 0x0D03,
    independentVowels: {
      0x0D05: 'a',
      0x0D06: 'aa',
      0x0D07: 'i',
      0x0D08: 'ee',
      0x0D09: 'u',
      0x0D0A: 'oo',
      0x0D0B: 'ru',
      0x0D0E: 'e',
      0x0D0F: 'ee',
      0x0D10: 'ai',
      0x0D12: 'o',
      0x0D13: 'oo',
      0x0D14: 'au',
    },
    matras: {
      0x0D3E: 'aa',
      0x0D3F: 'i',
      0x0D40: 'ee',
      0x0D41: 'u',
      0x0D42: 'oo',
      0x0D43: 'ru',
      0x0D46: 'e',
      0x0D47: 'ee',
      0x0D48: 'ai',
      0x0D4A: 'o',
      0x0D4B: 'oo',
      0x0D4C: 'au',
      0x0D57: 'au',
    },
    consonants: {
      0x0D15: 'k',
      0x0D16: 'kh',
      0x0D17: 'g',
      0x0D18: 'gh',
      0x0D19: 'ng',
      0x0D1A: 'ch',
      0x0D1B: 'chh',
      0x0D1C: 'j',
      0x0D1D: 'jh',
      0x0D1E: 'nj',
      0x0D1F: 't',
      0x0D20: 'th',
      0x0D21: 'd',
      0x0D22: 'dh',
      0x0D23: 'n',
      0x0D24: 'th',
      0x0D25: 'th',
      0x0D26: 'd',
      0x0D27: 'dh',
      0x0D28: 'n',
      0x0D29: 'n',
      0x0D2A: 'p',
      0x0D2B: 'ph',
      0x0D2C: 'b',
      0x0D2D: 'bh',
      0x0D2E: 'm',
      0x0D2F: 'y',
      0x0D30: 'r',
      0x0D31: 'r',
      0x0D32: 'l',
      0x0D33: 'l',
      0x0D34: 'zh',
      0x0D35: 'v',
      0x0D36: 'sh',
      0x0D37: 'sh',
      0x0D38: 's',
      0x0D39: 'h',
      0x0D7A: 'n',
      0x0D7B: 'n',
      0x0D7C: 'r',
      0x0D7D: 'l',
      0x0D7E: 'l',
      0x0D7F: 'k',
    },
    extras: {
      0x0D66: '0',
      0x0D67: '1',
      0x0D68: '2',
      0x0D69: '3',
      0x0D6A: '4',
      0x0D6B: '5',
      0x0D6C: '6',
      0x0D6D: '7',
      0x0D6E: '8',
      0x0D6F: '9',
    },
  );

  static const _tables = [_devanagari, _tamil, _telugu, _kannada, _malayalam];
  static const _nuktaOverrides = {
    0x0915: 'q',
    0x0916: 'kh',
    0x0917: 'gh',
    0x091C: 'z',
    0x0921: 'r',
    0x0922: 'rh',
    0x092B: 'f',
  };
  static const _chilluConsonants = {
    0x0D7A,
    0x0D7B,
    0x0D7C,
    0x0D7D,
    0x0D7E,
    0x0D7F
  };

  static _ScriptTable? _findTable(int cp) {
    for (final table in _tables) {
      if (cp >= table.start && cp <= table.end) return table;
    }
    return null;
  }

  static bool _shouldTransliterate(
    _ScriptTable table,
    SpeechLanguageSnapshot config,
  ) {
    // Devanagari is shared by Hindi, Marathi, Nepali and other languages.
    // A saved Hindi preference should never rewrite another selected language.
    if (table.code == 'hi' &&
        config.recognitionMode == 'auto' &&
        config.preferredLanguageHints.contains('mr')) return false;
    if (table.code == 'hi' &&
        config.requestLanguage != null &&
        config.requestLanguage != 'hi' &&
        config.requestLanguage != 'en') {
      return false;
    }
    final perLang = config.perLanguageWritingPreferences[table.code];
    if (perLang != null) {
      return perLang == 'romanized';
    }
    return config.writingStyle == 'romanized';
  }

  static const _devanagariBilabials = {0x092A, 0x092B, 0x092C, 0x092D, 0x092E};

  static String format(String text, SpeechLanguageSnapshot config) {
    final normalized = text
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAllMapped(RegExp(r' +([.,!?;:])'), (m) => m[1]!)
        .trim();
    if (normalized.isEmpty) return '';
    final hasAnyRomanizedPref = config.perLanguageWritingPreferences.values
        .any((style) => style == 'romanized');
    if (config.recognitionMode == 'auto' &&
        config.writingStyle == 'native' &&
        !hasAnyRomanizedPref) {
      return config.autoCapitalization
          ? _capitalizeSentences(normalized)
          : normalized;
    }
    if (config.recognitionMode == 'fixed' &&
        findSpeechLanguage(config.preferredLanguage)?.supportsWritingStyle ==
            false &&
        !hasAnyRomanizedPref) {
      return config.autoCapitalization
          ? _capitalizeSentences(normalized)
          : normalized;
    }

    final runes = normalized.runes.toList(growable: false);
    final out = StringBuffer();
    var idx = 0;

    while (idx < runes.length) {
      final cp = runes[idx];
      final table = _findTable(cp);
      if (table != null && _shouldTransliterate(table, config)) {
        final span = <int>[];
        while (idx < runes.length) {
          final cur = runes[idx];
          final curTable = _findTable(cur);
          if (curTable?.code == table.code || cur == 0x200C || cur == 0x200D) {
            span.add(cur);
            idx++;
          } else {
            break;
          }
        }
        out.write(_transliterateSpan(span, table));
      } else {
        out.writeCharCode(cp);
        idx++;
      }
    }

    final cleaned =
        out.toString().replaceAllMapped(RegExp(r' +([.,!?;:])'), (m) => m[1]!);
    return config.autoCapitalization ? _capitalizeSentences(cleaned) : cleaned;
  }

  static String _tamilContextConsonant(
    int cp,
    String defaultCons,
    int prevViramaBaseCp,
    int nextAfterViramaCp,
  ) {
    if (nextAfterViramaCp != -1) {
      if (cp == 0x0B9A && nextAfterViramaCp == 0x0B9A) return 'ch';
      if (cp == 0x0B99 && nextAfterViramaCp == 0x0B95) return 'n';
      if (cp == 0x0BB1 && nextAfterViramaCp == 0x0BB1) return 't';
      return defaultCons;
    }

    if (prevViramaBaseCp == 0x0B9A && cp == 0x0B9A) return 'ch';
    if (prevViramaBaseCp == 0x0B9E && cp == 0x0B9A) return 'j';
    if (prevViramaBaseCp == 0x0B99 && cp == 0x0B95) return 'g';
    if (prevViramaBaseCp == 0x0BB1 && cp == 0x0BB1) return 'r';
    if (prevViramaBaseCp == 0x0BA9 && cp == 0x0BB1) return 'dr';
    if ((prevViramaBaseCp == 0x0BA3 || prevViramaBaseCp == 0x0BA9) &&
        cp == 0x0B9F) {
      return 'd';
    }
    if (prevViramaBaseCp == 0x0BAE && cp == 0x0BAA) return 'b';
    if (prevViramaBaseCp == 0x0BA8 && cp == 0x0BA4) return 'dh';
    return defaultCons;
  }

  static String _transliterateSpan(List<int> cps, _ScriptTable table) {
    final out = StringBuffer();
    var i = 0;
    var prevViramaBaseCp = -1;
    while (i < cps.length) {
      final cp = cps[i];
      final extra = table.extras[cp];
      if (extra != null) {
        out.writeCharCode(cp);
        prevViramaBaseCp = -1;
        i++;
        continue;
      }

      final vowel = table.independentVowels[cp];
      if (vowel != null) {
        out.write(vowel);
        prevViramaBaseCp = -1;
        i++;
        continue;
      }

      if (cp == table.anusvara) {
        final nextCp = i + 1 < cps.length ? cps[i + 1] : -1;
        if (table.code == 'hi') {
          out.write(_devanagariBilabials.contains(nextCp) ? 'm' : 'n');
        } else {
          out.write('m');
        }
        prevViramaBaseCp = -1;
        i++;
        continue;
      }
      if (cp == table.chandrabindu) {
        out.write('n');
        prevViramaBaseCp = -1;
        i++;
        continue;
      }
      if (cp == table.visarga) {
        final nextCp = i + 1 < cps.length ? cps[i + 1] : -1;
        if (table.code == 'ta' && cp == 0x0B83 && nextCp == 0x0BAA) {
          out.write('f');
          final afterCons = i + 2 < cps.length ? cps[i + 2] : -1;
          final matra = table.matras[afterCons];
          if (afterCons == table.virama) {
            i += 3;
          } else if (matra != null) {
            out.write(matra);
            i += 3;
          } else {
            out.write('a');
            i += 2;
          }
          prevViramaBaseCp = -1;
          continue;
        }
        out.write('h');
        prevViramaBaseCp = -1;
        i++;
        continue;
      }

      var cons = table.consonants[cp];
      if (cons != null) {
        if (_chilluConsonants.contains(cp)) {
          out.write(cons);
          prevViramaBaseCp = -1;
          i++;
          continue;
        }

        if (table.nukta != -1 &&
            i + 1 < cps.length &&
            cps[i + 1] == table.nukta) {
          cons = _nuktaOverrides[cp] ?? cons;
          i++;
        }

        final nextCp = i + 1 < cps.length ? cps[i + 1] : -1;
        if (nextCp == table.virama) {
          final afterCons = i + 2 < cps.length ? cps[i + 2] : -1;
          final effective = table.code == 'ta'
              ? _tamilContextConsonant(cp, cons, prevViramaBaseCp, afterCons)
              : cons;
          out.write(effective);
          prevViramaBaseCp = cp;
          i += 2;
          continue;
        }

        // A single Tamil ka between vowels is generally voiced. A doubled
        // consonant after virama (e.g. irukku) stays unvoiced.
        final voiced = cp == 0x0B95 &&
            i > 0 &&
            prevViramaBaseCp == -1 &&
            (table.matras.containsKey(cps[i - 1]) ||
                table.independentVowels.containsKey(cps[i - 1]) ||
                table.consonants.containsKey(cps[i - 1]));
        final effective = voiced
            ? 'g'
            : table.code == 'ta'
                ? _tamilContextConsonant(cp, cons, prevViramaBaseCp, -1)
                : cons;
        prevViramaBaseCp = -1;

        final matra = table.matras[nextCp];
        if (matra != null) {
          out.write(effective);
          out.write(matra);
          i += 2;
          continue;
        }

        final atEnd = i + 1 >= cps.length;
        if (table.code == 'hi' && atEnd && out.isNotEmpty) {
          out.write(effective);
        } else {
          out.write(effective);
          out.write('a');
        }
        i++;
        continue;
      }

      if (cp == table.virama ||
          cp == table.nukta ||
          cp == 0x200C ||
          cp == 0x200D) {
        i++;
        continue;
      }

      prevViramaBaseCp = -1;
      final matraOnly = table.matras[cp];
      if (matraOnly != null) {
        out.write(matraOnly);
        i++;
        continue;
      }

      out.writeCharCode(cp);
      i++;
    }
    return out.toString();
  }

  static String _capitalizeSentences(String input) {
    return input.replaceAllMapped(
      RegExp(r'(^\s*|[.!?]\s+)([a-z])'),
      (match) => '${match.group(1)}${match.group(2)!.toUpperCase()}',
    );
  }
}
