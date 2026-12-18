import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/core/services/deepgram_response.dart';

void main() {
  Map<String, dynamic> response(dynamic duration, dynamic confidence) => {
        'metadata': {'duration': duration, 'request_id': 'fixture'},
        'results': {
          'channels': [
            {
              'alternatives': [
                {'transcript': 'office office 150', 'confidence': confidence}
              ]
            }
          ]
        }
      };
  test('rejects invalid duration and drops invalid confidence', () {
    for (final duration in [-1, double.nan, double.infinity, '3']) {
      expect(() => DeepgramTranscriptionResponse.parse(response(duration, .8)),
          throwsException);
    }
    for (final confidence in [-1, 2, double.nan, 'high']) {
      final result = DeepgramTranscriptionResponse.parse(response(3, confidence));
      expect(result.confidence, isNull);
      expect(result.transcript, 'office office 150');
      expect(result.detectedLanguages, isEmpty);
    }
  });
}
