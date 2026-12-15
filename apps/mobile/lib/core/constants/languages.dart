/// Centralized capability definition for every speech recognition language
/// supported by Svaram on Deepgram Nova-3.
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

  String get selectionPrompt => 'How should Svaram write your speech?';
}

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
    mixedNativeExample: 'നാളെ office ൽ meeting ഉണ്ട്.',
    mixedRomanizedExample: 'Naale office il meeting undu.',
    multilingualLimitationNote:
        'Malayalam uses Nova-3 single-language recognition and runs standalone when only Malayalam is active.',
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
    mixedRomanizedExample: 'Kal office mein meeting hai.',
  ),
];

const List<LanguageCapability> kOtherLanguages = [
  LanguageCapability(
    code: 'zh',
    englishName: 'Chinese',
    nativeName: '中文',
    compactBadge: '中文',
    supportsWritingStyle: false,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
  ),
  LanguageCapability(
    code: 'ja',
    englishName: 'Japanese',
    nativeName: '日本語',
    compactBadge: '日本語',
    supportsWritingStyle: false,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
  ),
  LanguageCapability(
    code: 'en',
    englishName: 'English',
    nativeName: 'English',
    compactBadge: 'EN',
    supportsWritingStyle: false,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
  ),
  LanguageCapability(
    code: 'es',
    englishName: 'Spanish',
    nativeName: 'Español',
    compactBadge: 'ES',
    supportsWritingStyle: false,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
  ),
  LanguageCapability(
    code: 'de',
    englishName: 'German',
    nativeName: 'Deutsch',
    compactBadge: 'DE',
    supportsWritingStyle: false,
    supportsNova3Fixed: true,
    supportsNova3MultilingualHint: true,
    supportsEnglishCodeSwitching: true,
  ),
];

const List<LanguageCapability> kSpeechLanguages = [
  ...kRomanizedLanguages,
  ...kOtherLanguages,
];

const List<String> kIndicLanguageCodes = ['ta', 'te', 'kn', 'ml', 'hi'];

Map<String, String> defaultPerLanguageWritingPreferences() => {
      for (final code in kIndicLanguageCodes) code: 'native',
    };

/// Resolves a stored or backend language identifier into a canonical Svaram
/// [LanguageCapability], or `null` for automatic / legacy `multi` values.
LanguageCapability? findSpeechLanguage(String? rawCode) {
  if (rawCode == null) return null;
  final normalized = rawCode.trim().toLowerCase();
  if (normalized.isEmpty || normalized == 'multi' || normalized == 'auto') {
    return null;
  }
  final base = normalized.split('-').first;
  for (final cap in kSpeechLanguages) {
    if (cap.code == base) return cap;
  }
  return null;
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

/// Validates and returns the Deepgram Nova-3 fixed-language query parameters.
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
  if (selected.length == 1 && selected.first == 'ml') {
    return {
      'model': 'nova-3',
      'language': 'ml',
      'languageHints': const <String>[],
      'excludedHints': const <String>[],
    };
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
    if (valid.length >= 20) break;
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
