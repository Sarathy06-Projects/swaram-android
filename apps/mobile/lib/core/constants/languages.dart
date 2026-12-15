class LanguageOption {
  const LanguageOption({
    required this.code,
    required this.name,
    required this.nativeName,
  });

  final String code;
  final String name;
  final String nativeName;
}

const List<LanguageOption> kSupportedLanguages = [
  LanguageOption(
    code: 'multi',
    name: 'Multilingual (Auto Code-Switching)',
    nativeName: 'Auto',
  ),
  LanguageOption(code: 'en-IN', name: 'English (India)', nativeName: 'English'),
  LanguageOption(code: 'en-US', name: 'English (US)', nativeName: 'English'),
  LanguageOption(code: 'ta', name: 'Tamil', nativeName: 'தமிழ்'),
  LanguageOption(code: 'hi', name: 'Hindi', nativeName: 'हिन्दी'),
  LanguageOption(code: 'te', name: 'Telugu', nativeName: 'తెలుగు'),
  LanguageOption(code: 'ml', name: 'Malayalam', nativeName: 'മലയാളം'),
  LanguageOption(code: 'es', name: 'Spanish', nativeName: 'Español'),
  LanguageOption(code: 'fr', name: 'French', nativeName: 'Français'),
  LanguageOption(code: 'de', name: 'German', nativeName: 'Deutsch'),
  LanguageOption(code: 'pt', name: 'Portuguese', nativeName: 'Português'),
  LanguageOption(code: 'ja', name: 'Japanese', nativeName: '日本語'),
  LanguageOption(code: 'it', name: 'Italian', nativeName: 'Italiano'),
];
