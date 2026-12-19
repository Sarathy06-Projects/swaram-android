import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/features/languages/languages_controller.dart';

void main() {
  test('English survives deselection and regional languages remain multiple',
      () {
    final prefs =
        LanguagePreferencesState(preferredLanguageHints: ['ta', 'te']);
    expect(prefs.recognitionMode, 'auto');
    expect(prefs.preferredLanguageHints, ['en', 'ta', 'te']);
    expect(prefs.copyWith(preferredLanguageHints: []).preferredLanguageHints,
        ['en']);
    expect(prefs.toSnapshot().requestLanguage, isNull);
    expect(
        prefs.toSnapshot().matchesGrant(
            'https://api.deepgram.com/v1/listen?model=nova-3&language=multi&language_hint=en&language_hint=ta&language_hint=te'),
        isTrue);
  });
  test('legacy fixed Tamil migrates to Tamil and English', () {
    final prefs = LanguagePreferencesState(
        recognitionMode: 'fixed', preferredLanguage: 'ta');
    expect(prefs.preferredLanguageHints, ['en', 'ta']);
    expect(prefs.toPayload()['recognitionMode'], 'auto');
  });
}
