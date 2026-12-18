import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:svaram/core/errors/app_exception.dart';
import 'package:svaram/core/services/deepgram_upload_service.dart';

void main() {
  late Directory dir;
  late File file;
  late Dio dio;
  late List<String> requests;
  late List<(String, String?)> answers;

  final wav = Uint8List(128);
  final header = ByteData.sublistView(wav);
  final fields = [
    0x46464952,
    120,
    0x45564157,
    0x20746d66,
    16,
    0x10001,
    16000,
    32000,
    0x100002,
    0x61746164,
    84
  ];
  for (var i = 0; i < fields.length; i++) {
    header.setUint32(i * 4, fields[i], Endian.little);
  }
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('swaram-upload');
    file = await File('${dir.path}/test.wav').writeAsBytes(wav);
    requests = [];
    answers = [];
    dio = Dio();
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      expect(options.followRedirects, isFalse);
      expect(options.uri.queryParametersAll['language_hint'], ['ta', 'en']);
      requests.add(options.uri.queryParameters['language']!);
      final stream = options.data as Stream<List<int>>;
      expect(await stream.expand((chunk) => chunk).length, 128);
      if (answers.isEmpty) {
        handler.reject(DioException(
            requestOptions: options, type: DioExceptionType.receiveTimeout));
        return;
      }
      final (text, language) = answers.removeAt(0);
      handler.resolve(Response(requestOptions: options, statusCode: 200, data: {
        'metadata': {'request_id': 'request-${requests.length}', 'duration': 2},
        'results': {
          'channels': [
            {
              'alternatives': [
                {
                  'transcript': text,
                  'words': [
                    if (language != null) {'language': language},
                  ],
                },
              ],
            },
          ],
        },
      }));
    }));
  });

  tearDown(() async {
    dio.close();
    await dir.delete(recursive: true);
  });

  Future<DeepgramTranscriptionResponse> upload() =>
      DeepgramUploadService(dio: dio).uploadAndTranscribe(
        filePath: file.path,
        uploadUrl:
            'https://api.deepgram.com/v1/listen?model=nova-3&language=multi&language_hint=ta&language_hint=en',
        accessToken: 'test',
      );

  test('rejects other destinations before dispatching a request', () async {
    await expectLater(
      DeepgramUploadService(dio: dio).uploadAndTranscribe(
        filePath: file.path,
        uploadUrl: 'https://example.invalid/v1/listen',
        accessToken: 'test',
      ),
      throwsA(isA<AppException>()
          .having((e) => e.code, 'code', 'INVALID_UPLOAD_GRANT')),
    );
    expect(requests, isEmpty);
    expect(await file.exists(), isFalse);
  });

  test('does not suppress an unexpected language or missing tags', () async {
    answers = [('bonjour', 'fr'), ('తెలుగు team', null)];
    expect((await upload()).detectedLanguages, ['fr']);
    await file.writeAsBytes(wav);
    expect((await upload()).transcript, 'తెలుగు team');
    expect(requests, ['multi', 'multi']);
    expect(await file.exists(), isFalse);
  });

  test('truncation is caught before dispatch', () async {
    await file.writeAsBytes(wav.sublist(0, 80));
    await expectLater(
        upload(),
        throwsA(
            isA<AppException>().having((e) => e.code, 'code', 'INVALID_WAV')));
    expect(requests, isEmpty);
  });

  test('network failures do not resend audio', () async {
    await expectLater(upload(), throwsA(isA<AppException>()));
    expect(requests, ['multi']);
    expect(await file.exists(), isFalse);
  });

  test('rejects silence and accepts selected regional tags', () async {
    answers = [('', null), ('வணக்கம் team', 'en-IN')];
    await expectLater(
        upload(),
        throwsA(
            isA<AppException>().having((e) => e.code, 'code', 'NO_SPEECH')));
    await file.writeAsBytes(wav);
    expect((await upload()).transcript, 'வணக்கம் team');
  });
}
