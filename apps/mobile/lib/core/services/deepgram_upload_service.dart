import 'dart:io';
import 'deepgram_response.dart';
export 'deepgram_response.dart';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import 'speech_diagnostics.dart';
import '../errors/app_exception.dart';

class DeepgramUploadService {
  DeepgramUploadService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: AppConfig.apiTimeout,
                receiveTimeout: AppConfig.uploadTimeout,
                sendTimeout: AppConfig.uploadTimeout,
              ),
            );

  final Dio _dio;

  /// Uploads a recorded WAV file directly to Deepgram /v1/listen using the
  /// short-lived Bearer JWT issued by POST /api/transcription/authorize.
  /// One recording gets one upload. Never resend it after an error or mismatch.
  /// Deletes the temporary local audio file in a finally block.
  Future<DeepgramTranscriptionResponse> uploadAndTranscribe({
    required String uploadUrl,
    required String accessToken,
    required String filePath,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const AppException(
        code: 'AUDIO_FILE_MISSING',
        message: 'Recorded audio file was not found.',
      );
    }

    try {
      await validateRecording(file);
      final result = await _postAndParse(uploadUrl, accessToken, file);
      if (result.transcript.trim().isEmpty) {
        throw const AppException(
          code: 'NO_SPEECH',
          message:
              'No speech recognized. Move closer to the microphone and try again.',
        );
      }
      return result;
    } on DioException catch (e) {
      throw AppException(
        code: 'TRANSCRIPTION_UPLOAD_FAILED',
        message: 'Transcription upload failed. Please try again.',
        statusCode: e.response?.statusCode,
      );
    } finally {
      if (await file.exists()) {
        await file.delete().catchError((_) => file);
      }
    }
  }

  Future<DeepgramTranscriptionResponse> _postAndParse(
    String uploadUrl,
    String accessToken,
    File file,
  ) async {
    // Validate the destination before sending any audio.
    if (uploadUrl.split('?').first != 'https://api.deepgram.com/v1/listen' ||
        uploadUrl.contains('#') ||
        accessToken.trim().isEmpty) {
      throw const AppException(
        code: 'INVALID_UPLOAD_GRANT',
        message: 'Invalid transcription authorization. Please try again.',
      );
    }
    final q = Uri.parse(uploadUrl).queryParametersAll;
    SpeechDiagnostics.record({
      'stage': 'recognition',
      'model': q['model'],
      'language': q['language'],
      'hints': q['language_hint'] ?? []
    });
    final timer = Stopwatch()..start();
    final response = await _dio.post<Map<String, dynamic>>(
      uploadUrl,
      data: file.openRead(),
      options: Options(
        followRedirects: false,
        contentType: 'audio/wav',
        responseType: ResponseType.json,
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Length': (await file.length()).toString(),
        },
      ),
    );

    SpeechDiagnostics.record({
      'stage': 'parse',
      'status': response.statusCode,
      'latencyMs': timer.elapsedMilliseconds
    });
    final result = DeepgramTranscriptionResponse.parse(response.data ?? {});
    if (result.requestId.isEmpty || result.durationSeconds <= 0) {
      throw const AppException(
        code: 'INVALID_DEEPGRAM_RESPONSE',
        message: 'Speech recognition returned incomplete recording metadata.',
      );
    }
    SpeechDiagnostics.record({
      'requestId': result.requestId,
      'detected': result.detectedLanguages,
      'returnedHints': result.languagesHinted,
      'raw': result.transcript
    });
    return result;
  }
}
