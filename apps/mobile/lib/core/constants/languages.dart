/// Centralized capability definition for every speech recognition language
/// supported by Swaram on Deepgram Nova-3 (55 multilingual + 48 monolingual).
class LanguageCapability {
  const LanguageCapability({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.compactBadge,
    required this.supportsWritingStyle,
    required this.supportsNova3Fixed,
    required this.supportsNova3MultilingualHint,
    this.supportsEnglishCodeSwitching = false,
    this.romanizedLabel,
    this.romanizedShortName,
    this.nativeExample,
    this.romanizedExample,
    this.mixedNativeExample,
    this.mixedRomanizedExample,
    this.multilingualLimitationNote,
  });

  final String code;
  final String englishName;
  final String nativeName;
  final String compactBadge;
  final bool supportsWritingStyle;
  final bool supportsNova3Fixed;
  final bool supportsNova3MultilingualHint;
  final bool supportsEnglishCodeSwitching;
  final String? romanizedLabel;
  final String? romanizedShortName;
  final String? nativeExample;
  final String? romanizedExample;
  final String? mixedNativeExample;
  final String? mixedRomanizedExample;
  final String? multilingualLimitationNote;

  String get selectionPrompt => 'How should Swaram write your speech?';
}

const List<String> kDefaultLanguageHints = ['en'];
const String kDefaultFixedLanguage = 'en';

const List<LanguageCapability> kRomanizedLanguages = [
  LanguageCapability(
    code: 'ta',
    englishName: 'Tamil',
    nativeName: 'தமிழ்',
    compactBadge: 'தமிழ்',
    supportsWritingStyle: true,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
    romanizedLabel: 'Romanized (Tanglish)',
    romanizedShortName: 'Tanglish',
    nativeExample: 'நான் வீட்டிற்கு செல்கிறேன்.',
    romanizedExample: 'Naan veetukku selgiren.',
    mixedNativeExample: 'நாளைக்கு meeting இருக்கு.',
    mixedRomanizedExample: 'Naalaikku meeting irukku.',
  ),
  LanguageCapability(
    code: 'te',
    englishName: 'Telugu',
    nativeName: 'తెలుగు',
    compactBadge: 'తెలుగు',
    supportsWritingStyle: true,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
    romanizedLabel: 'Romanized Telugu',
    romanizedShortName: 'Tenglish',
    nativeExample: 'నేను ఇంటికి వెళ్తున్నాను.',
    romanizedExample: 'Nenu intiki velthunnanu.',
    mixedNativeExample: 'రేపు office లో meeting ఉంది.',
    mixedRomanizedExample: 'Repu office lo meeting undi.',
  ),
  LanguageCapability(
    code: 'kn',
    englishName: 'Kannada',
    nativeName: 'ಕನ್ನಡ',
    compactBadge: 'ಕನ್ನಡ',
    supportsWritingStyle: true,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
    romanizedLabel: 'Romanized Kannada',
    romanizedShortName: 'Kanglish',
    nativeExample: 'ನಾನು ಮನೆಗೆ ಹೋಗುತ್ತಿದ್ದೇನೆ.',
    romanizedExample: 'Naanu manege hoguttiddene.',
    mixedNativeExample: 'ನಾಳೆ office ನಲ್ಲಿ meeting ಇದೆ.',
    mixedRomanizedExample: 'Naale office nalli meeting ide.',
  ),
  LanguageCapability(
    code: 'ml',
    englishName: 'Malayalam',
    nativeName: 'മലയാളം',
    compactBadge: 'മലയാളം',
    supportsWritingStyle: true,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: false,
    supportsEnglishCodeSwitching: false,
    romanizedLabel: 'Romanized Malayalam',
    romanizedShortName: 'Manglish',
    nativeExample: 'ഞാൻ വീട്ടിലേക്ക് പോകുന്നു.',
    romanizedExample: 'Njaan veettilekku pokunnu.',
    mixedNativeExample: 'നാളെ office meeting ഉണ്ട്.',
    mixedRomanizedExample: 'Naale office meeting undu.',
    multilingualLimitationNote:
        'Malayalam uses Nova-3 single-language recognition and runs standalone when selected.',
  ),
  LanguageCapability(
    code: 'hi',
    englishName: 'Hindi',
    nativeName: 'हिन्दी',
    compactBadge: 'हिन्दी',
    supportsWritingStyle: true,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
    romanizedLabel: 'Romanized Hindi',
    romanizedShortName: 'Hinglish',
    nativeExample: 'मैं घर जा रहा हूँ।',
    romanizedExample: 'Main ghar jaa raha hoon.',
    mixedNativeExample: 'कल office में meeting है.',
    mixedRomanizedExample: 'Kal office men meeting hai.',
  ),
];

LanguageCapability _multiLang(
  String code,
  String englishName,
  String nativeName, [
  String? badge,
]) =>
    LanguageCapability(
      code: code,
      englishName: englishName,
      nativeName: nativeName,
      compactBadge: badge ?? code.toUpperCase(),
      supportsWritingStyle: false,
      supportsNova3Fixed: true,
      supportsNova3MultilingualHint: true,
      supportsEnglishCodeSwitching: code != 'en',
    );

LanguageCapability _monoLang(
  String code,
  String englishName,
  String nativeName, [
  String? badge,
]) =>
    LanguageCapability(
      code: code,
      englishName: englishName,
      nativeName: nativeName,
      compactBadge: badge ?? code.toUpperCase(),
      supportsWritingStyle: false,
      supportsNova3Fixed: true,
      supportsNova3MultilingualHint: false,
      supportsEnglishCodeSwitching: false,
      multilingualLimitationNote:
          '$englishName uses Nova-3 single-language recognition and runs standalone when selected.',
    );

/// All 98 additional official Deepgram Nova-3 languages (English first, then
/// remaining 50 multilingual languages followed by 47 additional monolingual
/// languages — 103 total with the 5 Romanized languages above).
final List<LanguageCapability> kOtherLanguages = [
  _multiLang('en', 'English', 'English', 'EN'),
  _multiLang('zh', 'Chinese (Mandarin, Simplified)', '中文', '中文'),
  _multiLang('zh-HK', 'Chinese (Cantonese, Traditional)', '廣東話', 'HK'),
  _monoLang('zh-TW', 'Chinese (Mandarin, Traditional)', '繁體中文', 'TW'),
  _multiLang('ja', 'Japanese', '日本語', '日本語'),
  _multiLang('es', 'Spanish', 'Español'),
  _multiLang('de', 'German', 'Deutsch'),
  _multiLang('af', 'Afrikaans', 'Afrikaans'),
  _multiLang('ar', 'Arabic', 'العربية'),
  _multiLang('be', 'Belarusian', 'Беларуская'),
  _multiLang('bn', 'Bengali', 'বাংলা'),
  _multiLang('bs', 'Bosnian', 'Bosanski'),
  _multiLang('bg', 'Bulgarian', 'Български'),
  _multiLang('ca', 'Catalan', 'Català'),
  _multiLang('hr', 'Croatian', 'Hrvatski'),
  _multiLang('cs', 'Czech', 'Čeština'),
  _multiLang('da', 'Danish', 'Dansk'),
  _multiLang('nl', 'Dutch', 'Nederlands'),
  _multiLang('et', 'Estonian', 'Eesti'),
  _multiLang('fi', 'Finnish', 'Suomi'),
  _multiLang('nl-BE', 'Flemish', 'Vlaams', 'BE'),
  _multiLang('fr', 'French', 'Français'),
  _multiLang('gl', 'Galician', 'Galego'),
  _multiLang('el', 'Greek', 'Ελληνικά'),
  _multiLang('gu', 'Gujarati', 'ગુજરાતી'),
  _multiLang('he', 'Hebrew', 'עברית'),
  _multiLang('hu', 'Hungarian', 'Magyar'),
  _multiLang('id', 'Indonesian', 'Bahasa Indonesia'),
  _multiLang('it', 'Italian', 'Italiano'),
  _multiLang('ko', 'Korean', '한국어', '한국어'),
  _multiLang('lv', 'Latvian', 'Latviešu'),
  _multiLang('lt', 'Lithuanian', 'Lietuvių'),
  _multiLang('mk', 'Macedonian', 'Македонски'),
  _multiLang('ms', 'Malay', 'Bahasa Melayu'),
  _multiLang('mr', 'Marathi', 'मराठी'),
  _multiLang('no', 'Norwegian', 'Norsk'),
  _multiLang('fa', 'Persian', 'فارسی'),
  _multiLang('pl', 'Polish', 'Polski'),
  _multiLang('pt', 'Portuguese', 'Português'),
  _multiLang('ro', 'Romanian', 'Română'),
  _multiLang('ru', 'Russian', 'Русский'),
  _multiLang('sr', 'Serbian', 'Српски'),
  _multiLang('sk', 'Slovak', 'Slovenčina'),
  _multiLang('sl', 'Slovenian', 'Slovenščina'),
  _multiLang('sv', 'Swedish', 'Svenska'),
  _multiLang('tl', 'Tagalog', 'Tagalog'),
  _multiLang('th', 'Thai', 'ไทย'),
  _multiLang('tr', 'Turkish', 'Türkçe'),
  _multiLang('uk', 'Ukrainian', 'Українська'),
  _multiLang('vi', 'Vietnamese', 'Tiếng Việt'),
  _multiLang('xh', 'Xhosa', 'isiXhosa'),
  _multiLang('zu', 'Zulu', 'isiZulu'),
  _monoLang('ab', 'Abkhazian', 'Аԥсуа бызшәа'),
  _monoLang('ady', 'Adyghe', 'Адыгабзэ'),
  _monoLang('ak', 'Akan', 'Akan'),
  _monoLang('sq', 'Albanian', 'Shqip'),
  _monoLang('am', 'Amharic', 'አማርኛ'),
  _monoLang('hy', 'Armenian', 'Հայերեն'),
  _monoLang('as', 'Assamese', 'অসমীয়া'),
  _monoLang('az', 'Azerbaijani', 'Azərbaycan dili'),
  _monoLang('eu', 'Basque (Euskera)', 'Euskara'),
  _monoLang('brx', 'Bodo', 'बड़ो'),
  _monoLang('ckb', 'Central Kurdish', 'کوردیی ناوەندی'),
  _monoLang('dv', 'Divehi', 'ދިވެހި'),
  _monoLang('mhr', 'Eastern Mari', 'Олык марий'),
  _monoLang('ka', 'Georgian', 'ქართული'),
  _monoLang('ha', 'Hausa', 'Hausa'),
  _monoLang('is', 'Icelandic', 'Íslenska'),
  _monoLang('kbd', 'Kabardian', 'Къэбэрдейбзэ'),
  _monoLang('kab', 'Kabyle', 'Taqbaylit'),
  _monoLang('kln', 'Kalenjin', 'Kalenjin'),
  _monoLang('ks', 'Kashmiri', 'कॉशुर'),
  _monoLang('kk', 'Kazakh', 'Қазақ тілі'),
  _monoLang('rw', 'Kinyarwanda', 'Ikinyarwanda'),
  _monoLang('kok', 'Konkani', 'कोंकणी'),
  _monoLang('ky', 'Kyrgyz', 'Кыргызча'),
  _monoLang('lg', 'Luganda', 'Oluganda'),
  _monoLang('luo', 'Luo', 'Dholuo'),
  _monoLang('mn', 'Mongolian', 'Монгол хэл'),
  _monoLang('ne', 'Nepali', 'नेपाली'),
  _monoLang('kmr', 'Northern Kurdish', 'Kurmancî'),
  _monoLang('or', 'Odia', 'ଓଡ଼ିଆ'),
  _monoLang('ps', 'Pashto', 'پښتو'),
  _monoLang('pa', 'Punjabi', 'ਪੰਜਾਬੀ'),
  _monoLang('sat', 'Santali', 'ᱥᱟᱱᱛᱟᱲᱤ'),
  _monoLang('sd', 'Sindhi', 'سنڌي'),
  _monoLang('si', 'Sinhala', 'සිංහල'),
  _monoLang('nr', 'Southern Ndebele', 'isiNdebele'),
  _monoLang('sw', 'Swahili', 'Kiswahili'),
  _monoLang('dav', 'Taita', 'Kitaita'),
  _monoLang('tn', 'Tswana', 'Setswana'),
  _monoLang('ur', 'Urdu', 'اردو'),
  _monoLang('ug', 'Uyghur', 'ئۇيغۇرچە'),
  _monoLang('uz', 'Uzbek', 'Oʻzbekcha'),
  _monoLang('ve', 'Venda', 'Tshivenḓa'),
  _monoLang('cy', 'Welsh', 'Cymraeg'),
  _monoLang('fy', 'Western Frisian', 'Frysk'),
  _monoLang('yo', 'Yoruba', 'Yorùbá'),
];

final List<LanguageCapability> kSpeechLanguages = [
  ...kRomanizedLanguages,
  ...kOtherLanguages,
];

final Map<String, LanguageCapability> _kSpeechByLowerCode = {
  for (final cap in kSpeechLanguages) cap.code.toLowerCase(): cap,
};

const Map<String, String> _kCodeAliases = {
  'zh-cn': 'zh',
  'zh-hans': 'zh',
  'zh-hant': 'zh-tw',
};

const List<String> kIndicLanguageCodes = ['ta', 'te', 'kn', 'ml', 'hi'];

Map<String, String> defaultPerLanguageWritingPreferences() => {
      for (final code in kIndicLanguageCodes) code: 'native',
    };

/// Resolves a stored or backend language identifier into a canonical Swaram
/// [LanguageCapability], or `null` for automatic / legacy `multi` values.
/// Exact regional codes (`zh-HK`, `zh-TW`, `nl-BE`) are checked before base
/// fallback (`en-IN` -> `en`, `ta-IN` -> `ta`).
LanguageCapability? findSpeechLanguage(String? rawCode) {
  if (rawCode == null) return null;
  final normalized = rawCode.trim().toLowerCase();
  if (normalized.isEmpty || normalized == 'multi' || normalized == 'auto') {
    return null;
  }
  final alias = _kCodeAliases[normalized];
  if (alias != null) {
    return _kSpeechByLowerCode[alias];
  }
  final exact = _kSpeechByLowerCode[normalized];
  if (exact != null) return exact;

  final base = normalized.split('-').first;
  return _kSpeechByLowerCode[base];
}

bool isSupportedSpeechLanguageCode(String? code) =>
    findSpeechLanguage(code) != null;

class UnsupportedSpeechLanguageException implements Exception {
  UnsupportedSpeechLanguageException(this.code)
      : message =
            'Speech language "$code" is not supported on this Nova-3 configuration.';

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Validates and returns the Deepgram Nova-3 query specification.
/// Never falls back silently to English for an unsupported language code.
Map<String, dynamic> buildDeepgramQuerySpec({
  required String recognitionMode,
  String? preferredLanguage,
  List<String> preferredLanguageHints = const [],
}) {
  if (recognitionMode == 'fixed') {
    final cap = findSpeechLanguage(preferredLanguage);
    if (cap == null || !cap.supportsNova3Fixed) {
      throw UnsupportedSpeechLanguageException(preferredLanguage ?? 'null');
    }
    return {
      'model': 'nova-3',
      'language': cap.code,
      'languageHints': const <String>[],
      'excludedHints': const <String>[],
    };
  }

  final selected = sanitizeSelectedLanguages(preferredLanguageHints);
  if (selected.length == 1) {
    final cap = findSpeechLanguage(selected.first);
    if (cap != null && !cap.supportsNova3MultilingualHint) {
      return {
        'model': 'nova-3',
        'language': cap.code,
        'languageHints': const <String>[],
        'excludedHints': const <String>[],
      };
    }
  }

  final sanitized = sanitizeMultilingualHints(preferredLanguageHints);
  return {
    'model': 'nova-3',
    'language': 'multi',
    'languageHints': sanitized.acceptedHints,
    'excludedHints': sanitized.excludedHints,
  };
}

List<String> sanitizeSelectedLanguages(List<String> requestedCodes) {
  final seen = <String>{};
  final valid = <String>[];
  for (final raw in requestedCodes) {
    final cap = findSpeechLanguage(raw);
    if (cap == null || !seen.add(cap.code)) continue;
    valid.add(cap.code);
    if (valid.length >= 105) break;
  }
  return valid;
}

class MultilingualHintSanitizationResult {
  const MultilingualHintSanitizationResult({
    required this.acceptedHints,
    required this.excludedHints,
  });

  final List<String> acceptedHints;
  final List<String> excludedHints;
}

MultilingualHintSanitizationResult sanitizeMultilingualHints(
  List<String> requestedHints,
) {
  final seen = <String>{};
  final accepted = <String>[];
  final excluded = <String>[];

  for (final raw in requestedHints) {
    final cap = findSpeechLanguage(raw);
    if (cap == null) {
      final cleaned = raw.trim().toLowerCase();
      if (cleaned.isNotEmpty && !excluded.contains(cleaned)) {
        excluded.add(cleaned);
      }
      continue;
    }
    if (!seen.add(cap.code)) continue;
    if (cap.supportsNova3MultilingualHint) {
      accepted.add(cap.code);
    } else {
      excluded.add(cap.code);
    }
  }
  return MultilingualHintSanitizationResult(
    acceptedHints: accepted,
    excludedHints: excluded,
  );
}

List<String> sanitizeCustomKeyterms(List<String> rawTerms) {
  final cleaned = <String>[];
  final seen = <String>{};
  for (final raw in rawTerms) {
    final trimmed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty || trimmed.length > 64) continue;
    final key = trimmed.toLowerCase();
    if (seen.add(key)) {
      cleaned.add(trimmed);
      if (cleaned.length >= 50) break;
    }
  }
  return cleaned;
}

String formatLanguageDisplayName(String? rawCode) {
  if (rawCode == null ||
      rawCode.trim().isEmpty ||
      rawCode.toLowerCase() == 'multi' ||
      rawCode.toLowerCase() == 'auto') {
    return 'Automatic detection';
  }
  final cap = findSpeechLanguage(rawCode);
  if (cap != null) {
    return cap.code == 'en'
        ? cap.englishName
        : '${cap.englishName} (${cap.nativeName})';
  }
  return rawCode.toUpperCase();
}

String formatCompactLanguageBadge({
  required String recognitionMode,
  String? preferredLanguage,
  String? writingStyle,
  Map<String, String> perLanguageWritingPreferences = const {},
  List<String> preferredLanguageHints = const [],
}) {
  if (recognitionMode == 'auto') {
    if (preferredLanguageHints.length == 1) {
      final single = findSpeechLanguage(preferredLanguageHints.first);
      if (single != null) {
        final style = perLanguageWritingPreferences[single.code] ?? 'native';
        if (single.supportsWritingStyle && style == 'romanized') {
          return '${single.englishName} · ${single.romanizedShortName ?? 'Romanized'}';
        }
        return 'Auto · ${single.englishName}';
      }
    }
    if (preferredLanguageHints.length > 1) {
      return 'Multilingual · ${preferredLanguageHints.length}';
    }
    return writingStyle == 'romanized' ? 'Auto · Romanized' : 'Auto';
  }
  final cap = findSpeechLanguage(preferredLanguage);
  if (cap == null) return 'Auto';
  if (!cap.supportsWritingStyle) return cap.englishName;
  final style = perLanguageWritingPreferences[cap.code] ?? writingStyle ?? 'native';
  final shortStyle = style == 'romanized'
      ? (cap.romanizedShortName ?? 'Romanized')
      : cap.nativeName;
  return '${cap.englishName} · $shortStyle';
}

String formatSpeechSummaryLine({
  required String recognitionMode,
  String? preferredLanguage,
  required String writingStyle,
  Map<String, String> perLanguageWritingPreferences = const {},
  List<String> preferredLanguageHints = const [],
}) {
  if (recognitionMode == 'auto') {
    final romanizedCount = perLanguageWritingPreferences.entries
        .where((e) => e.value == 'romanized')
        .length;
    if (preferredLanguageHints.isNotEmpty) {
      final names = preferredLanguageHints
          .map((c) => findSpeechLanguage(c)?.englishName ?? c.toUpperCase())
          .take(3)
          .join(', ');
      final suffix = preferredLanguageHints.length > 3
          ? ' +${preferredLanguageHints.length - 3}'
          : '';
      return romanizedCount > 0
          ? 'Multilingual ($names$suffix) · Mixed styles'
          : 'Multilingual ($names$suffix)';
    }
    return romanizedCount > 0
        ? 'Multilingual · Mixed script styles'
        : 'Multilingual · Native scripts';
  }
  final cap = findSpeechLanguage(preferredLanguage);
  if (cap == null) return 'Multilingual';
  if (!cap.supportsWritingStyle) return cap.englishName;
  final style = perLanguageWritingPreferences[cap.code] ?? writingStyle;
  final styleLabel = style == 'romanized'
      ? (cap.romanizedShortName ?? cap.romanizedLabel ?? 'Romanized')
      : '${cap.nativeName} (Native)';
  return '${cap.englishName} · $styleLabel';
}
