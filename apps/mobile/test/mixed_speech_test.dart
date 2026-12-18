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

  test('Tamil spelling restoration runs only for explicit Tamil and English',
      () {
    const raw = 'நாளைக்கு மார்னிங் மீட்டிங் இருக்கு.';
    MixedSpeech render(String text, List<String> hints, {bool roman = false}) =>
        MixedSpeech.prepare(
            text,
            SpeechLanguageSnapshot(
              recognitionMode: 'auto',
              preferredLanguageHints: hints,
              perLanguageWritingPreferences: {
                'ta': roman ? 'romanized' : 'native'
              },
            ),
            ['ta'],
            {});
    const repeated = 'நாளைக்கு மார்னிங் ஆஃபீஸ் இருக்கு ஆஃபீஸ் போகணும்';
    expect(render(repeated, ['ta', 'en']).text,
        'நாளைக்கு morning office இருக்கு office போகணும்');
    expect(render(repeated, ['ta', 'en'], roman: true).text,
        'Naalaikku morning office irukku office poganum');
    expect(render('நாளைக்கு மோர்னிங் மீட்டின் இருக்கு.', ['ta', 'en']).text,
        'நாளைக்கு morning meeting இருக்கு.');
    expect(render('டீம்கிட்ட ஆபீஸில் இங்கிலீஷ்ல மீட்டின்', ['ta', 'en']).text,
        'Team-கிட்ட office-இல் English-ல மீட்டின்');
    expect(
        render('டீம்கிட்ட ஆபீஸில் இங்கிலீஷ்ல', ['ta', 'en'], roman: true).text,
        'Team-kitta office-il English-la');
    final mixed = render(raw, ['ta', 'en']);
    expect(mixed.text, 'நாளைக்கு morning meeting இருக்கு.');
    expect(mixed.languages, ['ta']);
    expect(mixed.englishWords, {'morning', 'meeting'});
    expect(render(raw, ['en', 'ta'], roman: true).text,
        'Naalaikku morning meeting irukku.');
    for (final hints in <List<String>>[
      [],
      ['ta'],
      ['hi', 'en']
    ]) {
      expect(render(raw, hints).text, raw);
    }
    expect(
        render('நான் office, 10 AM மீட்டிங்! கால் மீட்டிங்கில் மீட்டிங்2',
            ['ta', 'en']).text,
        'நான் office, 10 AM meeting! கால் meeting-இல் மீட்டிங்2');
    expect(render('இந்த ப்ராஜெக்ட் அப்டேட் வேண்டும்.', ['ta', 'en']).text,
        'இந்த project update வேண்டும்.');
  });

  test(
      'prompts are Tamil-English only, independent of script and respect user vocabulary',
      () {
    SpeechLanguageSnapshot config(List<String> hints,
            {String style = 'native',
            String mode = 'auto',
            List<String> custom = const ['Office', 'Swaram']}) =>
        SpeechLanguageSnapshot(
            recognitionMode: mode,
            preferredLanguageHints: hints,
            customKeyterms: custom,
            perLanguageWritingPreferences: {'ta': style});
    final terms = config(['ta', 'en']).recognitionKeyterms;
    expect(terms.take(2), ['Office', 'Swaram']);
    expect(terms, contains('meeting'));
    expect(terms, isNot(contains('office')));
    expect(config(['en', 'ta'], style: 'romanized').recognitionKeyterms, terms);
    for (final codes in <List<String>>[
      [],
      ['ta'],
      ['hi', 'en'],
      ['ta', 'en', 'hi']
    ]) {
      expect(config(codes).recognitionKeyterms, ['Office', 'Swaram']);
    }
    expect(config(['ta', 'en'], mode: 'fixed').recognitionKeyterms,
        ['Office', 'Swaram']);
    final full = List.generate(50, (i) => 'term$i');
    expect(config(['ta', 'en'], custom: full).recognitionKeyterms, full);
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
    expect(result.text, 'Naalaikku morning 10 AM meeting irukku.');
    expect(result.languages, ['ta', 'en']);
    expect(result.englishWords, {'meeting', 'morning'});
    final native = MixedSpeech.prepare(
      'நாளைக்கு morning 10 AM meeting இருக்கு.',
      const SpeechLanguageSnapshot(preferredLanguage: 'ta'),
      ['en-IN', 'ta', 'en'],
      {'meeting'},
    );
    expect(native.text, 'நாளைக்கு morning 10 AM meeting இருக்கு.');
    expect(native.languages, ['ta', 'en']);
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
      expect(recognized.languages, [entry.key, 'en']);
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
    expect(spanish.languages, ['es', 'en']);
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
