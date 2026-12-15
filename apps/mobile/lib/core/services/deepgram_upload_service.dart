import 'dart:io';
import 'dart:typed_data';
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
    this.confidence,
  });

  final String requestId;
  final String transcript;
  final double durationSeconds;
  final String? detectedLanguage;
  final List<String> detectedLanguages;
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
  /// When fixed bilingual mode (`language + en`) drifts to another language
  /// (e.g., Telugu instead of Tamil), transparently retries against
  /// [fallbackUploadUrl] (`language=<code>`).
  /// Deletes the temporary local audio file in a finally block.
  Future<DeepgramTranscriptionResponse> uploadAndTranscribe({
    required String uploadUrl,
    required String accessToken,
    required String filePath,
    String? fallbackUploadUrl,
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
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.lengthInBytes <= 44) {
        throw const AppException(
          code: 'RECORDING_TOO_SHORT',
          message: 'Recording was empty or too short. Speak clearly before stopping.',
        );
      }

      final primary = await _postAndParse(uploadUrl, accessToken, bytes);
      if (fallbackUploadUrl != null &&
          fallbackUploadUrl.isNotEmpty &&
          allowedLanguages.isNotEmpty &&
          responseHasDisallowedLanguage(
            transcript: primary.transcript,
            detectedLanguages: primary.detectedLanguages,
            allowedLanguages: allowedLanguages,
          )) {
        try {
          final strict = await _postAndParse(fallbackUploadUrl, accessToken, bytes);
          final primaryNonEn = allowedLanguages
              .map((c) => findSpeechLanguage(c)?.code ?? c)
              .where((c) => c != 'en')
              .toList(growable: false);
          final resolvedLang = strict.detectedLanguage ??
              (primaryNonEn.isNotEmpty ? primaryNonEn.first : null);
          return DeepgramTranscriptionResponse(
            requestId: strict.requestId.isNotEmpty ? strict.requestId : primary.requestId,
            transcript: strict.transcript,
            durationSeconds:
                strict.durationSeconds > 0 ? strict.durationSeconds : primary.durationSeconds,
            detectedLanguage: resolvedLang,
            detectedLanguages: strict.detectedLanguages.isNotEmpty
                ? strict.detectedLanguages
                : [if (resolvedLang != null) resolvedLang],
            confidence: strict.confidence ?? primary.confidence,
          );
        } catch (_) {
          // Retain primary response cleanly if strict fallback request fails transiently
        }
      }

      return primary;
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    } finally {
      if (await file.exists()) {
        await file.delete().catchError((_) => file);
      }
    }
  }

  Future<DeepgramTranscriptionResponse> _postAndParse(
    String uploadUrl,
    String accessToken,
    Uint8List bytes,
  ) async {
    Response<Map<String, dynamic>>? response;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        response = await _dio.post<Map<String, dynamic>>(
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
        break;
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        final isRetryable = status == 502 ||
            status == 503 ||
            status == 504 ||
            e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.receiveTimeout;
        if (attempt == 0 && isRetryable) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        rethrow;
      }
    }

    final data = response?.data ?? <String, dynamic>{};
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
    final words = firstAlt['words'];
    if (words is List) {
      for (final w in words) {
        if (w is Map) {
          final wl = w['language']?.toString().trim();
          if (wl != null && wl.isNotEmpty) detectedSet.add(wl);
        }
      }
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
      confidence: confidence,
    );
  }
}
