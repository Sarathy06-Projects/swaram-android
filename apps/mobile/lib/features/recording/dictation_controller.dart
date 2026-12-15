import 'dart:async';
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
      0.08, 0.10, 0.08, 0.12, 0.08, 0.10, 0.08, 0.12,
      0.08, 0.10, 0.08, 0.12, 0.08, 0.10, 0.08, 0.12,
      0.08, 0.10, 0.08, 0.12, 0.08, 0.10, 0.08, 0.12,
    ],
    this.transcriptId,
    this.transcriptText,
    this.detectedLanguage,
    this.detectedLanguages = const [],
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
  Future<Map<String, dynamic>>? _preAuthFuture;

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
          final amp =
              ((event['amplitude'] as num?)?.toDouble() ?? 0.0).clamp(0.05, 1.0);
          final nextWave = [...state.waveform.skip(1), amp];
          state = state.copyWith(amplitude: amp, waveform: nextWave);
        }
        break;
      case 'cancelled':
      case 'idle':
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
    if (state.phase == DictationPhase.completed ||
        state.phase == DictationPhase.error) {
      state = const DictationState.idle();
    }

    try {
      // Lock speech & output-script settings at session start so edits during recording
      // apply cleanly only to the next recording.
      final prefs = _ref.read(languagePreferencesProvider);
      _activeSessionSnapshot = prefs.toSnapshot();
      // Start backend authorization concurrently while user speaks so Stop -> upload hits 0ms auth wait.
      final authState = _ref.read(authControllerProvider);
      if (authState.status == AuthStatus.authenticated) {
        _preAuthFuture = _authorizeForSession(_activeSessionSnapshot!);
      } else {
        _preAuthFuture = null;
      }
      await _syncUsageLimitToNative();
      await _bridge.startRecording();
    } on PlatformException catch (e) {
      _activeSessionSnapshot = null;
      _preAuthFuture = null;
      final friendly = e.code == 'MICROPHONE_PERMISSION_DENIED'
          ? 'Microphone permission is required to record. Please allow Microphone access and try again.'
          : (e.message ?? 'Unable to start recording (${e.code}).');
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: friendly,
      );
    } catch (e) {
      _activeSessionSnapshot = null;
      _preAuthFuture = null;
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<Map<String, dynamic>> _authorizeForSession(
    SpeechLanguageSnapshot snapshot, {
    int estimatedDurationSeconds = 120,
  }) async {
    final querySpec = buildDeepgramQuerySpec(
      recognitionMode: snapshot.recognitionMode,
      preferredLanguage: snapshot.preferredLanguage,
      preferredLanguageHints: snapshot.preferredLanguageHints,
    );

    return _api.post(
      '/api/transcription/authorize',
      data: {
        'recognitionMode': snapshot.recognitionMode,
        'language': querySpec['language'],
        if (snapshot.preferredLanguage != null)
          'preferredLanguage': snapshot.preferredLanguage,
        'writingStyle': snapshot.writingStyle,
        if (snapshot.preferredLanguageHints.isNotEmpty)
          'preferredLanguageHints': snapshot.preferredLanguageHints,
        'codeSwitchEnglish': snapshot.codeSwitchEnglish,
        'indianEnglishAccent': snapshot.indianEnglishAccent,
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
    final pendingAuth = _preAuthFuture;
    _preAuthFuture = null;
    if (pendingAuth != null) {
      unawaited(
        pendingAuth.then((authData) async {
          final jid = authData['jobId'] as String?;
          if (jid != null && jid.isNotEmpty) {
            await _api
                .post('/api/transcription/complete', data: {
                  'jobId': jid,
                  'status': 'failed',
                  'errorCode': 'CANCELLED',
                })
                .catchError((_) => <String, dynamic>{});
          }
        }).catchError((_) {}),
      );
    }
    await _bridge.cancelRecording();
    state = const DictationState.idle();
  }

  Future<void> _syncUsageLimitToNative() async {
    final usage = _ref.read(usageSummaryProvider).valueOrNull;
    final maxSec = usage?.planName == 'Pro' ? 10800 : 120;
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
        final ok =
            await _ref.read(authControllerProvider.notifier).enterTestingSession();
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
    final pendingPreAuth = _preAuthFuture;
    _preAuthFuture = null;
    try {
      state = state.copyWith(
        phase: DictationPhase.processing,
        processingStep: DictationProcessingStep.authorizing,
      );
      final estimatedSec = ((durationMs + 999) ~/ 1000).clamp(1, 10800);
      late final Map<String, dynamic> authData;
      if (pendingPreAuth != null) {
        try {
          authData = await pendingPreAuth;
        } on AppException catch (e) {
          if (e.code == 'INSUFFICIENT_USAGE' ||
              e.statusCode == 401 ||
              e.statusCode == 400) {
            rethrow;
          }
          authData = await _authorizeForSession(
            sessionSnapshot,
            estimatedDurationSeconds: estimatedSec,
          );
        }
      } else {
        authData = await _authorizeForSession(
          sessionSnapshot,
          estimatedDurationSeconds: estimatedSec,
        );
      }

      jobId = authData['jobId'] as String;
      final uploadUrl = authData['uploadUrl'] as String;
      final fallbackUploadUrl = authData['fallbackUploadUrl'] as String?;
      final allowedLanguages = ((authData['allowedLanguages'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false);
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
        fallbackUploadUrl: fallbackUploadUrl,
        allowedLanguages: allowedLanguages,
      );

      if (mounted) {
        state = state.copyWith(
          phase: DictationPhase.processing,
          processingStep: DictationProcessingStep.formatting,
        );
      }

      final formattedText = OutputScriptFormatter.format(
        dgResult.transcript,
        sessionSnapshot,
      );

      final insertResult =
          formattedText.isNotEmpty ? 'COPIED' : 'EMPTY_TEXT';

      // Show result & insert text immediately; settle usage/history ledger concurrently.
      if (!mounted) return;
      state = DictationState(
        phase: DictationPhase.completed,
        durationMs: durationMs,
        transcriptText: formattedText,
        detectedLanguage: dgResult.detectedLanguage,
        detectedLanguages: dgResult.detectedLanguages,
        chargedSeconds: estimatedSec,
        insertStatus: insertResult,
        sessionLanguage: sessionSnapshot,
      );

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
          if (state.phase == DictationPhase.completed) {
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
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.message,
      );
    } on AppException catch (e) {
      if (jobId != null) {
        await _api
            .post('/api/transcription/complete', data: {
              'jobId': jobId,
              'status': 'failed',
              'errorCode': e.code,
            })
            .catchError((_) => <String, dynamic>{});
      }
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: e.message,
      );
    } catch (e) {
      state = DictationState(
        phase: DictationPhase.error,
        errorMessage: 'Transcription failed: $e',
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
