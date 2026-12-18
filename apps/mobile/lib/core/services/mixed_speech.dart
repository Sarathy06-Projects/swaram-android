import 'output_script_formatter.dart';

/// Deepgram owns recognition and language identification. Formatting only
/// converts regional scripts selected by the user.
class MixedSpeech {
  MixedSpeech(this.text, this.languages, this.englishWords);
  final String text;
  final List<String> languages;
  final Set<String> englishWords;

  static MixedSpeech prepare(String raw, SpeechLanguageSnapshot config,
      Iterable<String> detected, Set<String> taggedEnglish) {
    return MixedSpeech(OutputScriptFormatter.format(raw, config),
        detected.where((code) => code.isNotEmpty && code != 'multi').toSet().toList(),
        Set.of(taggedEnglish));
  }
}
