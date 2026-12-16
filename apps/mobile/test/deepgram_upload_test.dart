import 'dart:io';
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

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('swaram-upload');
    file = await File('${dir.path}/test.wav').writeAsBytes(List.filled(128, 1));
    requests = [];
    answers = [];
    dio = Dio();
    dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      expect(options.followRedirects, isFalse);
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
        uploadUrl: 'https://api.deepgram.com/v1/listen?language=multi',
        allowedLanguages: ['ta', 'en'],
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

  test('rejects unexpected language tags without a second upload', () async {
    answers = [('bonjour', 'fr')];
    await expectLater(
        upload(),
        throwsA(isA<AppException>()
            .having((e) => e.code, 'code', 'LANGUAGE_MISMATCH')));
    expect(requests, ['multi']);
    expect(await file.exists(), isFalse);
  });

  test('rejects unexpected script even when the model omits tags', () async {
    answers = [('తెలుగు', null)];
    await expectLater(upload(), throwsA(isA<AppException>()));
    expect(requests, ['multi']);
    expect(await file.exists(), isFalse);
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
    await file.writeAsBytes(List.filled(128, 1));
    expect((await upload()).transcript, 'வணக்கம் team');
  });
}
