import 'package:flutter_test/flutter_test.dart';
import '../lib/core/services/transcript_accumulator.dart';

Map<String, dynamic> result(String text, double start,
        {bool finalResult = true}) =>
    {
      'type': 'Results',
      'start': start,
      'duration': 1.0,
      'is_final': finalResult,
      'speech_final': true,
      'channel': {
        'alternatives': [
          {'transcript': text}
        ]
      },
    };

void main() {
  test('interims replace, final ranges deduplicate, spoken repetitions survive',
      () {
    final transcript = TranscriptAccumulator('a');
    transcript.accept('a', result('mor', 0, finalResult: false));
    transcript.accept('a', result('morning', 0, finalResult: false));
    expect(transcript.interim, 'morning');
    transcript.accept('a', result('office', 1));
    transcript.accept('a', result('office', 1));
    transcript.accept('a', result('office', 2));
    transcript.accept('a', result('morning', 0));
    transcript.accept('previous', result('wrong', 3));
    transcript.accept('a', {'type': 'UtteranceEnd'});
    expect(transcript.finalized, 'morning office office');
    expect(transcript.interim, '');
  });
}
