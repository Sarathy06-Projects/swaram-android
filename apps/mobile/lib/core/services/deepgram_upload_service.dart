import 'dart:io';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../constants/languages.dart';
import '../errors/app_exception.dart';

class DeepgramTranscriptionResponse {
  const DeepgramTranscriptionResponse({
    required this.requestId,
    required this.transcript,
    required this.durationSeconds,
    this.detectedLanguage,
    this.detectedLanguages = const [],
    this.englishWords = const {},
    this.confidence,
  });

  final String requestId;
  final String transcript;
  final double durationSeconds;
  final String? detectedLanguage;
  final List<String> detectedLanguages;
  final Set<String> englishWords;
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
  /// One recording gets one upload. Never resend it after an error or mismatch.
  /// Deletes the temporary local audio file in a finally block.
  Future<DeepgramTranscriptionResponse> uploadAndTranscribe({
    required String uploadUrl,
    required String accessToken,
    required String filePath,
    List<String> allowedLanguages = const [],
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const AppException(
        code: 'AUDIO_FILE_MISSING',
        message: 'Recorded audio file was not found.',
      );
    }

    try {
      if (await file.length() <= 44) {
        throw const AppException(
          code: 'RECORDING_TOO_SHORT',
          message: 'Recording was empty or too short. Speak clearly before stopping.',
        );
      }

      final result = await _postAndParse(uploadUrl, accessToken, file);
      bool mismatched() => responseHasDisallowedLanguage(
            transcript: result.transcript,
            detectedLanguages: result.detectedLanguages,
            allowedLanguages: allowedLanguages,
          );

      if (result.transcript.isEmpty) {
        throw const AppException(
          code: 'NO_SPEECH',
          message: 'No speech recognized. Move closer to the microphone and try again.',
        );
      }
      if (mismatched()) {
        throw const AppException(
          code: 'LANGUAGE_MISMATCH',
          message: 'Speech did not match your selected languages. Try again or choose a single language.',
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
        uploadUrl.contains('#') || accessToken.trim().isEmpty) {
      throw const AppException(
        code: 'INVALID_UPLOAD_GRANT',
        message: 'Invalid transcription authorization. Please try again.',
      );
    }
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

    final detectedSet = <String>{};
    final rawDetected = firstChannel['detected_language'] as String?;
    if (rawDetected != null && rawDetected.trim().isNotEmpty) {
      detectedSet.add(rawDetected.trim());
    }
    final altLangs = firstAlt['languages'];
    if (altLangs is List) {
      for (final entry in altLangs) {
        final code = entry?.toString().trim();
        if (code != null && code.isNotEmpty) detectedSet.add(code);
      }
    }
    final englishWords = <String>{};
    final words = firstAlt['words'];
    if (words is List) {
      for (final w in words) {
        if (w is Map) {
          final wl = w['language']?.toString().trim();
          if (wl != null && wl.isNotEmpty) detectedSet.add(wl);
          if (findSpeechLanguage(wl)?.code == 'en' && w['word'] is String) {
            englishWords.add((w['word'] as String).toLowerCase());
          }
        }
      }
    }

    final requested = Uri.parse(uploadUrl).queryParameters['language'];
    if (detectedSet.isEmpty && requested != null && requested != 'multi') {
      detectedSet.add(findSpeechLanguage(requested)?.code ?? requested);
    }
    final detectedLanguages = detectedSet.toList(growable: false);
    final detectedLanguage =
        (rawDetected != null && rawDetected.trim().isNotEmpty)
            ? rawDetected.trim()
            : (detectedLanguages.isNotEmpty ? detectedLanguages.first : null);
    final confidence = (firstAlt['confidence'] as num?)?.toDouble();

    return DeepgramTranscriptionResponse(
      requestId: requestId,
      transcript: transcript,
      durationSeconds: duration,
      detectedLanguage: detectedLanguage,
      detectedLanguages: detectedLanguages,
      englishWords: englishWords,
      confidence: confidence,
    );
  }
}
