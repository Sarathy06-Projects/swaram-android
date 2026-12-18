import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/core/constants/languages.dart';
import 'package:svaram/core/services/mixed_speech.dart';
import 'package:svaram/core/services/output_script_formatter.dart';
import 'package:svaram/features/transcription/mixed_transcript_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mode and explicit selection alone choose recognition', () {
    for (final language in kSpeechLanguages) {
      for (final mode in ['fixed', 'auto']) {
        final snapshot = SpeechLanguageSnapshot(
          recognitionMode: mode,
          preferredLanguage: mode == 'fixed' ? language.code : null,
          preferredLanguageHints: [language.code],
        );
        expect(
            snapshot.requestLanguage, mode == 'fixed' ? language.code : null);
        expect(snapshot.recognitionLanguages.toSet(), {language.code});
        expect(snapshot.mixEnglish, isFalse);
      }
    }
  });

  test('native output and provider language tags remain unchanged', () {
    const raw = '  ???? morning office ???????.  ';
    final result = MixedSpeech.prepare(raw,
        const SpeechLanguageSnapshot(preferredLanguage: 'ta'), ['ta'], {});
    expect(result.text, raw);
    expect(result.languages, ['ta']);
    expect(result.englishWords, isEmpty);
  });

  test('English is an independent hint', () {
    const multi = SpeechLanguageSnapshot(
      recognitionMode: 'auto',
      preferredLanguageHints: ['ta', 'hi', 'te'],
    );
    expect(multi.requestLanguage, isNull);
    expect(multi.recognitionLanguages, ['ta', 'hi', 'te']);
    const unrestricted = SpeechLanguageSnapshot(
      recognitionMode: 'auto',
      preferredLanguageHints: [],
    );
    expect(unrestricted.recognitionLanguages, isEmpty);
  });

  test('preserves native text, English words and times before romanizing', () {
    const config = SpeechLanguageSnapshot(
      preferredLanguage: 'ta',
      perLanguageWritingPreferences: {'ta': 'romanized'},
    );
    final result = MixedSpeech.prepare(
      'நாளைக்கு morning 10 AM meeting இருக்கு .',
      config,
      ['ta-IN'],
      {},
    );
    expect(result.text, 'Naalaikku morning 10 AM meeting irukku .');
    expect(result.languages, ['ta-IN']);
    expect(result.englishWords, isEmpty);
    final native = MixedSpeech.prepare(
      'நாளைக்கு morning 10 AM meeting இருக்கு.',
      const SpeechLanguageSnapshot(preferredLanguage: 'ta'),
      ['en-IN', 'ta', 'en'],
      {'meeting'},
    );
    expect(native.text, 'நாளைக்கு morning 10 AM meeting இருக்கு.');
    expect(native.languages, ['en-IN', 'ta', 'en']);
    final localOnly =
        MixedSpeech.prepare('நாளைக்கு இருக்கு.', config, ['ta'], {});
    expect(localOnly.languages, ['ta']);
  });

  test('preserves explicit strict mode and English in other scripts', () {
    for (final entry in {
      'hi': 'कल मीटिंग है',
      'te': 'రేపు మీటింగ్ ఉంది',
      'kn': 'ನಾಳೆ ಮೀಟಿಂಗ್ ಇದೆ',
      'ml': 'നാളെ മീറ്റിംഗ് ഉണ്ട്',
      'bn': 'কাল মিটিং আছে',
    }.entries) {
      final result = MixedSpeech.prepare(
          entry.value,
          SpeechLanguageSnapshot(preferredLanguage: entry.key),
          [entry.key],
          {});
      expect(result.text, entry.value);
      expect(result.languages, [entry.key]);
      final recognized = MixedSpeech.prepare(
          '${entry.value} meeting',
          SpeechLanguageSnapshot(preferredLanguage: entry.key),
          [entry.key],
          {});
      expect(recognized.text, endsWith(' meeting'));
      expect(recognized.languages, [entry.key]);
      final strict = MixedSpeech.prepare(
          entry.value,
          SpeechLanguageSnapshot(
              preferredLanguage: entry.key, codeSwitchEnglish: false),
          [entry.key],
          {});
      expect(strict.text, entry.value);
      expect(strict.languages, [entry.key]);
    }
    final marathi = MixedSpeech.prepare(
      'उद्या meeting आहे',
      const SpeechLanguageSnapshot(
          preferredLanguage: 'mr',
          perLanguageWritingPreferences: {'hi': 'romanized'}),
      ['mr'],
      {},
    );
    expect(marathi.text, 'उद्या meeting आहे');
    final spanish = MixedSpeech.prepare(
        'Mañana tenemos meeting.',
        const SpeechLanguageSnapshot(preferredLanguage: 'es'),
        ['en', 'es'],
        {'meeting'});
    expect(spanish.languages, ['en', 'es']);
    expect(spanish.text, 'Mañana tenemos meeting.');
  });

  testWidgets('mixed preview keeps a time together and opens the editor',
      (tester) async {
    var editing = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
      width: 300,
      child: MixedTranscriptPreview(
        text: 'Naalaikku morning 10 AM meeting irukku',
        languages: const ['ta', 'en'],
        englishWords: const {'morning', 'meeting'},
        onEdit: () => editing = true,
      ),
    ))));
    expect(find.text('10 AM'), findsOneWidget);
    expect(find.text('Tamil + English detected'), findsOneWidget);
    await tester.tap(find.text('meeting'));
    expect(editing, isTrue);
  });
}
