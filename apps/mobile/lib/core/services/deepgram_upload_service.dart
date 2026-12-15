import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../errors/app_exception.dart';

class DeepgramTranscriptionResponse {
  const DeepgramTranscriptionResponse({
    required this.requestId,
    required this.transcript,
    required this.durationSeconds,
    this.detectedLanguage,
    this.confidence,
  });

  final String requestId;
  final String transcript;
  final double durationSeconds;
  final String? detectedLanguage;
  final double? confidence;
}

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
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.lengthInBytes <= 44) {
        throw const AppException(
          code: 'RECORDING_TOO_SHORT',
          message: 'Recording was empty or too short. Speak clearly before stopping.',
        );
      }

      final response = await _dio.post<Map<String, dynamic>>(
        uploadUrl,
        data: bytes,
        options: Options(
          contentType: 'audio/wav',
          responseType: ResponseType.json,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Length': bytes.lengthInBytes.toString(),
          },
        ),
      );

      final data = response.data ?? <String, dynamic>{};
      final metadata = (data['metadata'] as Map<String, dynamic>?) ?? {};
      final results = (data['results'] as Map<String, dynamic>?) ?? {};
      final channels = (results['channels'] as List<dynamic>?) ?? const [];
      final firstChannel =
          channels.isNotEmpty ? channels.first as Map<String, dynamic> : <String, dynamic>{};
      final alternatives = (firstChannel['alternatives'] as List<dynamic>?) ?? const [];
      final firstAlt =
          alternatives.isNotEmpty ? alternatives.first as Map<String, dynamic> : <String, dynamic>{};

      final requestId = (metadata['request_id'] as String?) ?? '';
      final duration = (metadata['duration'] as num?)?.toDouble() ?? 0.0;
      final transcript = ((firstAlt['transcript'] as String?) ?? '').trim();
      final detectedLanguage = firstChannel['detected_language'] as String?;
      final confidence = (firstAlt['confidence'] as num?)?.toDouble();

      return DeepgramTranscriptionResponse(
        requestId: requestId,
        transcript: transcript,
        durationSeconds: duration,
        detectedLanguage: detectedLanguage,
        confidence: confidence,
      );
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    } finally {
      if (await file.exists()) {
        await file.delete().catchError((_) => file);
      }
    }
  }
}
