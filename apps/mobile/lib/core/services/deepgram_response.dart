import '../errors/app_exception.dart';

class DeepgramTranscriptionResponse {
  const DeepgramTranscriptionResponse({
    required this.requestId,
    required this.transcript,
    required this.durationSeconds,
    this.detectedLanguage,
    this.detectedLanguages = const [],
    this.englishWords = const {},
    this.confidence,
    this.languagesHinted = const [],
    this.hasLanguageHints = false,
    this.words = const [],
  });

  final String requestId;
  final String transcript;
  final double durationSeconds;
  final String? detectedLanguage;
  final List<String> detectedLanguages;
  final Set<String> englishWords;
  final double? confidence;
  final List<String> languagesHinted;
  final bool hasLanguageHints;
  final List<Map<String, dynamic>> words;

  // Swaram records a single mono channel. Alternatives are competing hypotheses.
  static DeepgramTranscriptionResponse parse(Map<String, dynamic> data) {
    const invalid = AppException(
        code: 'INVALID_DEEPGRAM_RESPONSE',
        message: 'Could not read the speech recognition response.');
    final metadata = data['metadata'];
    double? finiteNumber(dynamic value, {bool probability = false}) {
      if (value is! num || !value.isFinite || value < 0) return null;
      if (probability && value > 1) return null;
      return value.toDouble();
    }

    final duration = metadata is Map ? metadata['duration'] : null;
    if (duration != null && finiteNumber(duration) == null) throw invalid;
    final results = data['results'];
    final channels = results is Map ? results['channels'] : null;
    if (channels is! List || channels.length != 1 || channels.first is! Map) {
      throw invalid;
    }
    final channel = channels.first as Map;
    final alternatives = channel['alternatives'];
    if (alternatives is! List ||
        alternatives.isEmpty ||
        alternatives.first is! Map) {
      throw invalid;
    }
    final alt = alternatives.first as Map;
    final transcript = alt['transcript'];
    if (transcript is! String) throw invalid;
    List<String> tags(dynamic values) => values is List
        ? values
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : [];
    final words = alt['words'] is List
        ? (alt['words'] as List)
            .whereType<Map<String, dynamic>>()
            .toList(growable: false)
        : const <Map<String, dynamic>>[];
    final detected = <String>{
      ...tags([channel['detected_language']]),
      ...tags(alt['languages']),
      ...tags(words.map((w) => w['language']).toList()),
    };
    final english = <String>{
      for (final word in words)
        if (word['language'] is String &&
            (word['language'] as String).split('-').first == 'en' &&
            word['word'] is String)
          (word['word'] as String).toLowerCase(),
    };
    return DeepgramTranscriptionResponse(
      requestId: metadata is Map && metadata['request_id'] is String
          ? metadata['request_id'] as String
          : '',
      durationSeconds: finiteNumber(duration) ?? 0,
      transcript: transcript,
      detectedLanguage: detected.firstOrNull,
      detectedLanguages: detected.toList(),
      confidence: finiteNumber(alt['confidence'], probability: true),
      words: words,
      languagesHinted: tags(alt['languages_hinted']),
      hasLanguageHints: alt['languages_hinted'] is List,
      englishWords: english,
    );
  }
}
