import 'dart:io';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import 'speech_diagnostics.dart';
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
    this.languagesHinted = const [],
    this.words = const [],
  });

  final String requestId;
  final String transcript;
  final double durationSeconds;
  final String? detectedLanguage;
  final List<String> detectedLanguages;
  final Set<String> englishWords;
  final double? confidence;
  final List<String> languagesHinted;
  final List<Map<String, dynamic>> words;

  // Swaram records a single mono channel. Alternatives are competing hypotheses.
  static DeepgramTranscriptionResponse parse(Map<String, dynamic> data) {
    const invalid = AppException(
        code: 'INVALID_DEEPGRAM_RESPONSE',
        message: 'Could not read the speech recognition response.');
    final metadata = data['metadata'];
    final results = data['results'];
    final channels = results is Map ? results['channels'] : null;
    if (channels is! List || channels.length != 1 || channels.first is! Map)
      throw invalid;
    final channel = channels.first as Map;
    final alternatives = channel['alternatives'];
    if (alternatives is! List ||
        alternatives.isEmpty ||
        alternatives.first is! Map) throw invalid;
    final alt = alternatives.first as Map;
    final transcript = alt['transcript'];
    if (transcript is! String) throw invalid;
    List<String> tags(dynamic values) => values is List
        ? values
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : [];
    final words = alt['words'] is List
        ? (alt['words'] as List)
            .whereType<Map<String, dynamic>>()
            .toList(growable: false)
        : const <Map<String, dynamic>>[];
    final detected = <String>{
      ...tags([channel['detected_language']]),
      ...tags(alt['languages']),
      ...tags(words.map((w) => w['language']).toList()),
    };
    final english = <String>{
      for (final word in words)
        if (word['language'] is String &&
            (word['language'] as String).split('-').first == 'en' &&
            word['word'] is String)
          (word['word'] as String).toLowerCase(),
    };
    return DeepgramTranscriptionResponse(
      requestId: metadata is Map && metadata['request_id'] is String
          ? metadata['request_id'] as String
          : '',
      durationSeconds: metadata is Map && metadata['duration'] is num
          ? (metadata['duration'] as num).toDouble()
          : 0,
      transcript: transcript,
      detectedLanguage: detected.firstOrNull,
      detectedLanguages: detected.toList(),
      confidence: alt['confidence'] is num
          ? (alt['confidence'] as num).toDouble()
          : null,
      words: words,
      languagesHinted: tags(alt['languages_hinted']),
      englishWords: english,
    );
  }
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
    SpeechDiagnostics.record({
      'requestId': result.requestId,
      'detected': result.detectedLanguages,
      'returnedHints': result.languagesHinted,
      'raw': result.transcript
    });
    return result;
  }
}
