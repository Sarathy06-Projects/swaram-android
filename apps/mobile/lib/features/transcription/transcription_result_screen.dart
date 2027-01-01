import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/providers.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart' show menuBackground;
import '../recording/dictation_controller.dart';
import '../usage/usage_controller.dart';
import 'mixed_transcript_preview.dart';

class TranscriptionResultScreen extends ConsumerStatefulWidget {
  const TranscriptionResultScreen({super.key});

  @override
  ConsumerState<TranscriptionResultScreen> createState() =>
      _TranscriptionResultScreenState();
}

class _TranscriptionResultScreenState
    extends ConsumerState<TranscriptionResultScreen> {
  late final TextEditingController _textController;
  late final String _initialText;
  bool _isSaving = false;
  bool _editing = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _initialText = ref.read(dictationControllerProvider).transcriptText ?? '';
    _textController = TextEditingController(text: _initialText);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _deleteAndClose(String? transcriptId) async {
    setState(() => _isSaving = true);
    if (transcriptId != null && transcriptId.isNotEmpty) {
      try {
        await ref
            .read(apiClientProvider)
            .delete('/api/transcription/$transcriptId');
        ref.invalidate(transcriptHistoryProvider);
      } catch (_) {}
    }
    if (mounted) _goHome();
  }

  void _goHome() {
    if (_leaving) return;
    _leaving = true;
    ref.read(dictationControllerProvider.notifier).reset();
    context.go('/home');
  }

  Future<void> _saveAndRecordAgain(String? transcriptId) async {
    final text = _textController.text.trim();
    setState(() => _isSaving = true);
    if (transcriptId != null &&
        transcriptId.isNotEmpty &&
        text.isNotEmpty &&
        text != _initialText.trim()) {
      try {
        await ref.read(apiClientProvider).patch(
          '/api/transcription/$transcriptId',
          data: {'transcriptText': text},
        );
        if (mounted) ref.invalidate(transcriptHistoryProvider);
      } catch (_) {
        if (!mounted || _leaving) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your changes. Try again.'),
          ),
        );
        return;
      }
    }

    if (!mounted || _leaving) return;
    await ref.read(dictationControllerProvider.notifier).startDictation();
    if (mounted && !_leaving) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DictationState>(dictationControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (!_leaving && next.phase == DictationPhase.recording) {
        context.go('/recording');
      }
    });

    final state = ref.watch(dictationControllerProvider);
    final isError = state.phase == DictationPhase.error;
    final hasTranscript = _textController.text.trim().isNotEmpty;
    final selected = state.sessionLanguage?.recognitionLanguages ?? const [];
    final reported =
        state.detectedLanguage ?? state.detectedLanguages.firstOrNull;
    final reportedCode = findSpeechLanguage(reported)?.code;
    final languageMismatch = reportedCode != null &&
        selected.isNotEmpty &&
        !selected.contains(reportedCode);

    final mixed = state.detectedLanguages.length > 1 &&
        state.detectedLanguages.contains('en');
    final preview = mixed &&
        !_editing &&
        hasTranscript &&
        _initialText == _textController.text &&
        _initialText.length <= 1200;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final scaffold = SvaramAmbientScaffold(
      backgroundColor: menuBackground,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _goHome,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (isError
                          ? SvaramTheme.dangerRed
                          : SvaramTheme.successGreen)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isError ? 'Error' : 'Ready',
                  style: TextStyle(
                    color: isError
                        ? SvaramTheme.dangerRed
                        : SvaramTheme.successGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isError
                    ? 'Transcription failed.'
                    : (hasTranscript
                        ? 'Your text is ready.'
                        : 'No speech detected.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderColor),
                  ),
                  child: isError
                      ? Center(
                          child: Text(
                            state.errorMessage ?? 'Unable to transcribe audio.',
                            textAlign: TextAlign.center,
                            style:
                                const TextStyle(color: SvaramTheme.dangerRed),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Transcript',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                                const Spacer(),
                                if (preview)
                                  TextButton.icon(
                                    onPressed: () =>
                                        setState(() => _editing = true),
                                    icon: const Icon(Icons.edit_outlined,
                                        size: 16),
                                    label: const Text('Edit'),
                                  ),
                                TextButton(
                                  onPressed: _isSaving
                                      ? null
                                      : () =>
                                          _deleteAndClose(state.transcriptId),
                                  child: const Text(
                                    'Delete',
                                    style:
                                        TextStyle(color: SvaramTheme.dangerRed),
                                  ),
                                ),
                              ],
                            ),
                            if (languageMismatch)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Deepgram detected ${formatLanguageDisplayName(reported)} outside your selected languages. Review the transcript before using it.',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: SvaramTheme.warningOrange,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: preview
                                  ? MixedTranscriptPreview(
                                      text: _textController.text,
                                      languages: state.detectedLanguages,
                                      englishWords: state.englishWords,
                                      onEdit: () =>
                                          setState(() => _editing = true),
                                    )
                                  : TextField(
                                      autofocus: _editing,
                                      controller: _textController,
                                      maxLines: null,
                                      expands: true,
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        border: InputBorder.none,
                                        hintText:
                                            'No speech was detected in this recording. Speak clearly closer to the mic and try again.',
                                      ),
                                      style: TextStyle(
                                        fontSize: 16,
                                        height: 1.55,
                                        color: textPrimary,
                                      ),
                                    ),
                            ),
                            Text(
                              () {
                                if (preview) {
                                  return 'Charged: ${state.chargedSeconds}s';
                                }
                                final langDisplay =
                                    state.detectedLanguages.length > 1
                                        ? state.detectedLanguages
                                            .map(formatLanguageDisplayName)
                                            .join(' + ')
                                        : formatLanguageDisplayName(
                                            state.detectedLanguage);
                                return 'Charged: ${state.chargedSeconds}s · Detected: $langDisplay';
                              }(),
                              style:
                                  TextStyle(fontSize: 12, color: textSecondary),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 16),
              if (!isError) ...[
                FilledButton(
                  onPressed: _isSaving
                      ? null
                      : () => _saveAndRecordAgain(state.transcriptId),
                  child: Text(
                    hasTranscript ? 'Save & Record Again' : 'Record Again',
                  ),
                ),
                if (hasTranscript) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                          ClipboardData(text: _textController.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied to clipboard')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy text'),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Use the floating bubble in WhatsApp, Gmail, or browsers to dictate and insert text straight into your active field.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ] else ...[
                FilledButton(
                  onPressed: _isSaving ? null : () => _saveAndRecordAgain(null),
                  child: const Text('Try recording again'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _goHome,
                  child: const Text('Back to Home'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: scaffold,
    );
  }
}
