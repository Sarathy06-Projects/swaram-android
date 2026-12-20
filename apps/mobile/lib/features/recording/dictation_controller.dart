import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/constants/languages.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/services/deepgram_upload_service.dart';
import '../../core/services/native_bridge.dart';
import '../../core/services/speech_diagnostics.dart';
import '../../core/services/mixed_speech.dart';
import '../../core/services/output_script_formatter.dart';
import '../authentication/auth_controller.dart';
import '../languages/languages_controller.dart';
import '../usage/usage_controller.dart';

enum DictationPhase {
  idle,
  recording,
  paused,
  processing,
  completed,
  error,
}

enum DictationProcessingStep {
  preparingAudio,
  authorizing,
  transcribing,
  formatting,
}

const int kWaveformBarCount = 24;

class DictationState {
  const DictationState({
    required this.phase,
    this.processingStep = DictationProcessingStep.preparingAudio,
    this.durationMs = 0,
    this.maxDurationSeconds = 120,
    this.amplitude = 0.0,
    this.waveform = const [
      0.08,
      0.10,
      0.08,
      0.12,
      0.08,
      0.10,
      0.08,
      0.12,
      0.08,
      0.10,
      0.08,
      0.12,
      0.08,
      0.10,
      0.08,
      0.12,
      0.08,
      0.10,
      0.08,
      0.12,
      0.08,
      0.10,
      0.08,
      0.12,
    ],
    this.transcriptId,
    this.transcriptText,
    this.detectedLanguage,
    this.detectedLanguages = const [],
    this.englishWords = const {},
    this.chargedSeconds = 0,
    this.insertStatus,
    this.errorMessage,
    this.sessionLanguage,
  });

  const DictationState.idle() : this(phase: DictationPhase.idle);

  final DictationPhase phase;
  final DictationProcessingStep processingStep;
  final int durationMs;
  final int maxDurationSeconds;
  final double amplitude;
  final List<double> waveform;
  final String? transcriptId;
  final String? transcriptText;
  final String? detectedLanguage;
  final List<String> detectedLanguages;
  final Set<String> englishWords;
  final int chargedSeconds;
  final String? insertStatus;
  final String? errorMessage;
  final SpeechLanguageSnapshot? sessionLanguage;

  bool get isSessionActive =>
      phase == DictationPhase.recording ||
      phase == DictationPhase.paused ||
      phase == DictationPhase.processing;

  DictationState copyWith({
    DictationPhase? phase,
    DictationProcessingStep? processingStep,
    int? durationMs,
    int? maxDurationSeconds,
    double? amplitude,
    List<double>? waveform,
    String? transcriptId,
    String? transcriptText,
    String? detectedLanguage,
    List<String>? detectedLanguages,
    int? chargedSeconds,
    String? insertStatus,
    String? errorMessage,
    SpeechLanguageSnapshot? sessionLanguage,
  }) {
    return DictationState(
      phase: phase ?? this.phase,
      processingStep: processingStep ?? this.processingStep,
      durationMs: durationMs ?? this.durationMs,
      maxDurationSeconds: maxDurationSeconds ?? this.maxDurationSeconds,
      amplitude: amplitude ?? this.amplitude,
      waveform: waveform ?? this.waveform,
      transcriptId: transcriptId ?? this.transcriptId,
      transcriptText: transcriptText ?? this.transcriptText,
      detectedLanguage: detectedLanguage ?? this.detectedLanguage,
      detectedLanguages: detectedLanguages ?? this.detectedLanguages,
      englishWords: englishWords,
      chargedSeconds: chargedSeconds ?? this.chargedSeconds,
      insertStatus: insertStatus ?? this.insertStatus,
      errorMessage: errorMessage ?? this.errorMessage,
      sessionLanguage: sessionLanguage ?? this.sessionLanguage,
    );
  }
}

class DictationController extends StateNotifier<DictationState> {
  DictationController(this._ref)
      : _bridge = _ref.read(nativeBridgeProvider),
        _api = _ref.read(apiClientProvider),
        _upload = _ref.read(deepgramUploadServiceProvider),
        super(const DictationState.idle()) {
    _eventSub = _bridge.recordingEvents.listen(_handleNativeEvent);
  }

  final Ref _ref;
  final NativeBridge _bridge;
  final ApiClient _api;
  final DeepgramUploadService _upload;
  StreamSubscription<Map<String, dynamic>>? _eventSub;
  SpeechLanguageSnapshot? _activeSessionSnapshot;

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'started':
        final maxSec = (event['maxDurationSeconds'] as num?)?.toInt() ?? 120;
        _activeSessionSnapshot ??=
            _ref.read(languagePreferencesProvider).toSnapshot();
        state = DictationState(
          phase: DictationPhase.recording,
          durationMs: 0,
          maxDurationSeconds: maxSec,
          sessionLanguage: _activeSessionSnapshot,
        );
        break;
      case 'paused':
        final ms = (event['durationMs'] as num?)?.toInt() ?? state.durationMs;
        if (state.phase == DictationPhase.recording ||
            state.phase == DictationPhase.paused) {
          state = state.copyWith(
            phase: DictationPhase.paused,
            durationMs: ms,
            amplitude: 0.0,
          );
        }
        break;
      case 'resumed':
        final ms = (event['durationMs'] as num?)?.toInt() ?? state.durationMs;
        if (state.phase == DictationPhase.paused ||
            state.phase == DictationPhase.recording) {
          state = state.copyWith(
            phase: DictationPhase.recording,
            durationMs: ms,
          );
        }
        break;
      case 'duration':
        final ms = (event['durationMs'] as num?)?.toInt() ?? 0;
        final isPaused = (event['paused'] as bool?) ?? false;
        final maxSec = (event['maxDurationSeconds'] as num?)?.toInt();
        if (state.phase == DictationPhase.recording ||
            state.phase == DictationPhase.paused) {
          state = state.copyWith(
            phase: isPaused ? DictationPhase.paused : DictationPhase.recording,
            durationMs: ms,
            maxDurationSeconds: maxSec,
          );
        }
        break;
      case 'amplitude':
        if (state.phase == DictationPhase.recording) {
          final amp = ((event['amplitude'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.05, 1.0);
          final nextWave = [...state.waveform.skip(1), amp];
          state = state.copyWith(amplitude: amp, waveform: nextWave);
        }
        break;
      case 'cancelled':
      case 'idle':
        _activeSessionSnapshot = null;
        state = const DictationState.idle();
        break;
      case 'processing':
        final ms = (event['durationMs'] as num?)?.toInt() ?? state.durationMs;
        state = DictationState(
          phase: DictationPhase.processing,
          processingStep: DictationProcessingStep.transcribing,
          durationMs: ms,
          maxDurationSeconds: state.maxDurationSeconds,
          sessionLanguage: _activeSessionSnapshot ?? state.sessionLanguage,
        );
        break;
      case 'stopped':
        final filePath = event['filePath'] as String?;
        final durationMs = (event['durationMs'] as num?)?.toInt() ?? 0;
        if (filePath != null && filePath.isNotEmpty) {
          _processRecordedAudio(filePath, durationMs);
        } else {
          state = const DictationState.idle();
        }
        break;
      case 'native_completed':
        final source = event['source'] as String?;
        final text = (event['transcriptText'] as String?) ?? '';
        final lang = event['detectedLanguage'] as String?;
        final rawLangs = event['detectedLanguages'];
        final langs = rawLangs is List
            ? rawLangs.map((e) => e.toString()).toList(growable: false)
            : <String>[if (lang != null) lang];
        final charged = (event['chargedSeconds'] as num?)?.toInt() ?? 0;
        final durMs = (event['durationMs'] as num?)?.toInt() ?? 0;
        final insertStatus = event['insertStatus'] as String?;
        final snapshot = _activeSessionSnapshot;
        _activeSessionSnapshot = null;
        _ref.invalidate(usageSummaryProvider);
        _ref.invalidate(transcriptHistoryProvider);
        if (source != 'app' && state.phase == DictationPhase.idle) {
          break;
        }
        state = DictationState(
          phase: DictationPhase.completed,
          durationMs: durMs,
          transcriptText: text,
          detectedLanguage: lang,
          detectedLanguages: langs,
          chargedSeconds: charged,
          insertStatus: insertStatus,
          sessionLanguage: snapshot,
        );
        break;
      case 'error':
        _activeSessionSnapshot = null;
        final msg = (event['message'] as String?) ??
            'Recording failed (${(event['code'] as String?) ?? 'ERROR'}).';
        state = DictationState(
          phase: DictationPhase.error,
          errorMessage: msg,
        );
        break;
    }
  }

  Future<void> startDictation() async {
    if (state.phase == DictationPhase.recording ||
        state.phase == DictationPhase.paused ||
        state.phase == DictationPhase.processing) {
      return;
    }
    final usage = _ref.read(usageSummaryProvider).valueOrNull;
    if (usage != null && usage.remainingSeconds <= 0) {
      state = const DictationState(
        phase: DictationPhase.error,
        errorMessage:
            'No dictation time remains. Check Usage for your plan and allowance.',
      );
      return;
    }
    if (state.phase == DictationPhase.completed ||
        state.phase == DictationPhase.error) {
      state = const DictationState.idle();
    }

    try {
      // Lock speech & output-script settings at session start so edits during recording
      // apply cleanly only to the next recording.
      final prefs = _ref.read(languagePreferencesProvider);
      _activeSessionSnapshot = prefs.toSnapshot();
      await _syncUsageLimitToNative();
      await _bridge.startRecording();
    } on PlatformException catch (e) {
      _activeSessionSnapshot = null;
      final friendly = e.code == 'MICROPHONE_PERMISSION_DENIED'
          ? 'Microphone permission is required to record. Please allow Microphone access and try again.'
          : (e.message ?? 'Unable to start recording (${e.code}).');
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: friendly,
      );
    } catch (e) {
      _activeSessionSnapshot = null;
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<Map<String, dynamic>> _authorizeForSession(
    SpeechLanguageSnapshot snapshot, {
    required int estimatedDurationSeconds,
  }) async {
    final selected = snapshot.recognitionLanguages;
    final fixed = snapshot.requestLanguage;
    buildDeepgramQuerySpec(
        recognitionMode: snapshot.recognitionMode,
        preferredLanguage: fixed,
        preferredLanguageHints: selected);
    return _api.post(
      '/api/transcription/authorize',
      data: {
        'recognitionMode': fixed == null ? 'auto' : 'fixed',
        'language': fixed ?? 'multi',
        if (fixed != null) 'preferredLanguage': fixed,
        if (fixed == null) 'preferredLanguageHints': selected,
        'autoPunctuation': snapshot.autoPunctuation,
        if (fixed != null) 'codeSwitchEnglish': false,
        'indianEnglishAccent': fixed == 'en' && snapshot.indianEnglishAccent,
        if (snapshot.customKeyterms.isNotEmpty)
          'customKeyterms': snapshot.customKeyterms,
        'estimatedDurationSeconds': estimatedDurationSeconds.clamp(1, 10800),
      },
    );
  }

  Future<void> pauseDictation() async {
    await _bridge.pauseRecording();
  }

  Future<void> resumeDictation() async {
    await _bridge.resumeRecording();
  }

  Future<void> stopDictation() async {
    await _bridge.stopRecording();
  }

  Future<void> cancelDictation() async {
    _activeSessionSnapshot = null;
    await _bridge.cancelRecording();
    state = const DictationState.idle();
  }

  Future<void> _syncUsageLimitToNative() async {
    final usage = _ref.read(usageSummaryProvider).valueOrNull;
    final maxSec = usage?.recordingLimitSeconds ?? 120;
    final prefs = _ref.read(languagePreferencesProvider);
    await _bridge.saveSpeechPreferences(prefs.toPayload());
    await _bridge.syncNativeState(
      apiBaseUrl: AppConfig.apiBaseUrl,
      preferredLanguage: prefs.preferredLanguage ?? 'multi',
      autoPunctuation: prefs.autoPunctuation,
      maxRecordingSeconds: maxSec,
      saveHistory: prefs.historyEnabled,
      hapticFeedback: prefs.hapticFeedback,
    );
  }

  Future<void> _processRecordedAudio(String filePath, int durationMs) async {
    final audio = File(filePath);
    try {
      await _processSession(filePath, durationMs);
    } finally {
      // Authorization can fail before the uploader takes ownership.
      if (await audio.exists()) await audio.delete().catchError((_) => audio);
    }
  }

  Future<void> _processSession(String filePath, int durationMs) async {
    final sessionSnapshot = _activeSessionSnapshot ??
        _ref.read(languagePreferencesProvider).toSnapshot();
    _activeSessionSnapshot = null;

    state = DictationState(
      phase: DictationPhase.processing,
      processingStep: DictationProcessingStep.preparingAudio,
      durationMs: durationMs,
      maxDurationSeconds: state.maxDurationSeconds,
      sessionLanguage: sessionSnapshot,
    );

    // Ensure session exists before authorizing
    var auth = _ref.read(authControllerProvider);
    final isLocalHost = AppConfig.apiBaseUrl.contains('127.0.0.1') ||
        AppConfig.apiBaseUrl.contains('localhost');
    if (auth.status != AuthStatus.authenticated) {
      if (kDebugMode && isLocalHost) {
        final ok = await _ref
            .read(authControllerProvider.notifier)
            .enterTestingSession();
        if (!ok) {
          state = const DictationState(
            phase: DictationPhase.error,
            errorMessage:
                'Authentication session unavailable. Sign in or check backend server connectivity.',
          );
          return;
        }
        auth = _ref.read(authControllerProvider);
      } else {
        state = const DictationState(
          phase: DictationPhase.error,
          errorMessage: 'Please sign in with Google before transcribing.',
        );
        return;
      }
    }

    String? jobId;
    try {
      state = state.copyWith(
        phase: DictationPhase.processing,
        processingStep: DictationProcessingStep.authorizing,
      );
      final estimatedSec = ((durationMs + 999) ~/ 1000).clamp(1, 10800);
      SpeechDiagnostics.record({
        'stage': 'authorization',
        'mode': sessionSnapshot.recognitionMode,
        'selected': sessionSnapshot.recognitionLanguages,
        'scripts': sessionSnapshot.perLanguageWritingPreferences
      }, reset: true);
      // Request the short-lived grant only when the WAV file is ready.
      final authData = await _authorizeForSession(
        sessionSnapshot,
        estimatedDurationSeconds: estimatedSec,
      );
      jobId = authData['jobId'] as String;
      final uploadUrl = authData['uploadUrl'] as String;
      if (!sessionSnapshot.matchesGrant(uploadUrl)) {
        throw const AppException(
            code: 'INVALID_RECOGNITION_CONFIG',
            message:
                'The transcription service returned different language settings. No audio was uploaded.');
      }
      SpeechDiagnostics.record({'stage': 'audio', 'job': jobId});
      final accessToken = authData['accessToken'] as String;

      if (mounted) {
        state = state.copyWith(
          phase: DictationPhase.processing,
          processingStep: DictationProcessingStep.transcribing,
        );
      }

      final dgResult = await _upload.uploadAndTranscribe(
        uploadUrl: uploadUrl,
        accessToken: accessToken,
        filePath: filePath,
      );

      if (mounted) {
        state = state.copyWith(
          phase: DictationPhase.processing,
          processingStep: DictationProcessingStep.formatting,
        );
      }

      if (sessionSnapshot.requestLanguage == null &&
          dgResult.hasLanguageHints &&
          !sessionSnapshot.matchesReturnedHints(dgResult.languagesHinted)) {
        throw const AppException(
          code: 'DEEPGRAM_HINT_MISMATCH',
          message:
              'Deepgram returned different language hints for this recording. Please try again.',
        );
      }

      final transform = Stopwatch()..start();
      SpeechDiagnostics.record({'stage': 'transform'});
      final mixed = MixedSpeech.prepare(
        dgResult.transcript,
        sessionSnapshot,
        {
          ...dgResult.detectedLanguages,
          if (dgResult.detectedLanguage != null) dgResult.detectedLanguage!
        },
        dgResult.englishWords,
      );
      final formattedText = mixed.text;
      SpeechDiagnostics.record({
        'stage': 'result',
        'final': formattedText,
        'transformUs': transform.elapsedMicroseconds
      });

      // In-app results are copied only when the user taps Copy.
      if (!mounted) return;
      state = DictationState(
        phase: DictationPhase.completed,
        durationMs: durationMs,
        transcriptText: formattedText,
        detectedLanguage: dgResult.detectedLanguage,
        detectedLanguages: mixed.languages,
        englishWords: mixed.englishWords,
        chargedSeconds: estimatedSec,
        sessionLanguage: sessionSnapshot,
      );

      final completedSession = state;
      final completeFuture = _api.post(
        '/api/transcription/complete',
        data: {
          'jobId': jobId,
          'status': 'completed',
          'transcriptText': formattedText,
          if (dgResult.detectedLanguage != null)
            'detectedLanguage': dgResult.detectedLanguage,
          if (dgResult.confidence != null) 'confidence': dgResult.confidence,
          'audioDurationSeconds': dgResult.durationSeconds > 0
              ? dgResult.durationSeconds
              : durationMs / 1000.0,
          if (dgResult.requestId.isNotEmpty)
            'deepgramRequestId': dgResult.requestId,
        },
      );

      unawaited(
        completeFuture.then((completeData) {
          if (!mounted) return;
          final transcriptMap =
              completeData['transcript'] as Map<String, dynamic>?;
          final settledSeconds =
              (completeData['chargedSeconds'] as num?)?.toInt();
          if (identical(state, completedSession)) {
            state = state.copyWith(
              transcriptId: transcriptMap?['id'] as String?,
              chargedSeconds: settledSeconds ?? state.chargedSeconds,
            );
          }
          _ref.invalidate(usageSummaryProvider);
          _ref.invalidate(transcriptHistoryProvider);
        }).catchError((_) {}),
      );
    } on UnsupportedSpeechLanguageException catch (e) {
      SpeechDiagnostics.record({'failure': 'UNSUPPORTED_LANGUAGE'});
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.message,
      );
    } on AppException catch (e) {
      SpeechDiagnostics.record({'failure': e.code, 'status': e.statusCode});
      if (jobId != null) {
        await _api.post('/api/transcription/complete', data: {
          'jobId': jobId,
          'status': 'failed',
          'errorCode': e.code,
        }).catchError((_) => <String, dynamic>{});
      }
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.message,
      );
    } catch (e) {
      SpeechDiagnostics.record({'failure': e.runtimeType.toString()});
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: 'Transcription failed. Please try again.',
      );
    }
  }

  void reset() {
    state = const DictationState.idle();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    super.dispose();
  }
}

final dictationControllerProvider =
    StateNotifierProvider<DictationController, DictationState>((ref) {
  return DictationController(ref);
});
