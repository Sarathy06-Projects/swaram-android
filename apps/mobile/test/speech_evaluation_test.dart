import 'dart:convert';
import 'dart:io';
import 'package:svaram/core/constants/languages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/core/services/deepgram_upload_service.dart';
import 'package:svaram/core/services/mixed_speech.dart';
import 'package:svaram/core/services/output_script_formatter.dart';

void main() {
  test('language registry matches server catalog', () {
    final contract = jsonDecode(File('test/nova3.json').readAsStringSync());
    expect(speechRegistryVersion, contract['version']);
    for (final lang in kSpeechLanguages) {
      expect(lang.supportsNova3Fixed, contract['fixed'].contains(lang.code),
          reason: lang.code);
      expect(lang.supportsNova3MultilingualHint,
          contract['hints'].contains(lang.code),
          reason: lang.code);
      expect(
          lang.supportsWritingStyle, contract['romanized'].contains(lang.code),
          reason: lang.code);
    }
  });
  test('raw transcript, word tags and hints stay distinct', () {
    final r = DeepgramTranscriptionResponse.parse({
      'results': {
        'channels': [
          {
            'alternatives': [
              {
                'transcript': 'நான் tomorrow office போகணும்.',
                'confidence': 0.91,
                'languages': ['ta'],
                'languages_hinted': ['ta', 'en'],
                'words': [
                  {'word': 'நான்', 'language': 'ta', 'start': 0.0},
                  {'word': 'tomorrow', 'language': 'en', 'start': 0.4},
                  {'word': 'office', 'confidence': 0.9},
                  {'word': 'போகணும்', 'language': 'ta'}
                ],
              }
            ]
          }
        ]
      }
    });
    expect(r.languagesHinted, ['ta', 'en']);
    expect(r.detectedLanguages, ['ta', 'en']);
    expect(r.words[2]['confidence'], 0.9);
    expect(r.englishWords, {'tomorrow'});
    const config = SpeechLanguageSnapshot(
        recognitionMode: 'auto',
        preferredLanguageHints: ['ta', 'en'],
        perLanguageWritingPreferences: {'ta': 'romanized'});
    expect(
        MixedSpeech.prepare(
                r.transcript, config, r.detectedLanguages, r.englishWords)
            .text,
        'Naan tomorrow office poganum.');
    expect(r.transcript, 'நான் tomorrow office போகணும்.');
    expect(OutputScriptFormatter.format('NASA ௧௨, OK!\nநான் office.', config),
        'NASA ௧௨, OK!\nNaan office.');
    expect(() => DeepgramTranscriptionResponse.parse({}), throwsException);
  });

  test('stale API cannot switch the decoder or drop soft hints', () {
    const config = SpeechLanguageSnapshot(
        recognitionMode: 'auto', preferredLanguageHints: ['ta', 'en']);
    const url =
        'https://api.deepgram.com/v1/listen?model=nova-3&language=multi';
    expect(
        config.matchesGrant('$url&language_hint=en&language_hint=ta'), isTrue);
    expect(config.matchesGrant('$url&language_hint=en,ta'), isFalse);
    expect(config.matchesGrant(url.replaceAll('multi', 'ta')), isFalse);
    expect(config.matchesReturnedHints(['en-IN', 'ta']), isTrue);
    expect(config.matchesReturnedHints(['te', 'en']), isFalse);
    expect(config.matchesReturnedHints([]), isFalse);
  });
  final dir = Platform.environment['SWARAM_PUBLIC_SPEECH_DIR'];
  if (dir == null) return;
  test('offline replay of real recordings with production parser and formatter',
      () {
    final cases =
        jsonDecode(File('$dir/cases.json').readAsStringSync()) as List;
    for (final c in cases) {
      final id = c['id'];
      final saved = jsonDecode(File('$dir/$id.json').readAsStringSync());
      c['status'] = saved['status'];
      c['ms'] = saved['ms'];
      if (saved['data'] == null) continue;
      final result = DeepgramTranscriptionResponse.parse(saved['data']);
      final lang = c['language'] as String;
      final hints = List<String>.from(saved['hints']);
      String render(String style, [String? input]) => MixedSpeech.prepare(
              input ?? result.transcript,
              SpeechLanguageSnapshot(
                  recognitionMode: hints.isEmpty ? 'fixed' : 'auto',
                  preferredLanguage: hints.isEmpty ? lang : null,
                  preferredLanguageHints: hints,
                  perLanguageWritingPreferences: {lang: style}),
              result.detectedLanguages,
              result.englishWords)
          .text;
      c['raw'] = result.transcript;
      c['native'] = render('native');
      c['romanized'] = render('romanized');
      c['romanFromReference'] = render('romanized',
          (c['reference'] as String).replaceAll(RegExp('[a-zA-Z]+'), ' '));
      c['detected'] = result.detectedLanguages;
      c['returnedHints'] = result.languagesHinted;
      c['duration'] = result.durationSeconds;
      c['requestHints'] = hints;
      expect(result.languagesHinted, hints);
      expect((result.durationSeconds - (c['seconds'] as num)).abs(),
          lessThan(0.1));
      expect(result.transcript.trim(), isNotEmpty);
      for (final word in RegExp('[a-zA-Z]+').allMatches(result.transcript)) {
        expect((c['romanized'] as String).toLowerCase(),
            contains(word[0]!.toLowerCase()));
      }
    }
    File('$dir/replay.json').writeAsStringSync(jsonEncode(cases));
  });
}
