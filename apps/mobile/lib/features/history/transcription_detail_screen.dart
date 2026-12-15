import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/theme/svaram_theme.dart';
import '../usage/usage_controller.dart';

class TranscriptionDetailScreen extends ConsumerStatefulWidget {
  const TranscriptionDetailScreen({
    super.key,
    required this.transcriptId,
    this.item,
  });

  final String transcriptId;
  final TranscriptItem? item;

  @override
  ConsumerState<TranscriptionDetailScreen> createState() =>
      _TranscriptionDetailScreenState();
}

class _TranscriptionDetailScreenState
    extends ConsumerState<TranscriptionDetailScreen> {
  late final TextEditingController _controller;
  bool _isEditing = false;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.item?.transcriptText ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveEdits() async {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(apiClientProvider).patch(
        '/api/transcription/${widget.transcriptId}',
        data: {'transcriptText': trimmed},
      );
      ref.invalidate(transcriptHistoryProvider);
      if (mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transcript updated')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to save changes to server')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteTranscript() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete transcript?'),
        content: const Text('This permanently removes this transcript from history.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: SvaramTheme.dangerRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await ref
          .read(apiClientProvider)
          .delete('/api/transcription/${widget.transcriptId}');
      ref.invalidate(transcriptHistoryProvider);
      if (mounted) Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to delete transcript')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final item = widget.item;

    return SvaramAmbientScaffold(
      appBar: AppBar(
        title: const Text('Transcript details'),
        actions: [
          if (item != null)
            IconButton(
              onPressed: _isBusy ? null : _deleteTranscript,
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: SvaramTheme.dangerRed,
              ),
              tooltip: 'Delete transcript',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: item == null
            ? Center(child: Text('Transcript ID: ${widget.transcriptId}'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _DetailMeta(
                          label: 'Duration',
                          value: '${item.audioDurationSeconds}s',
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),
                        _DetailMeta(
                          label: 'Language',
                          value: item.detectedLanguage ?? item.language,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),
                        _DetailMeta(
                          label: 'Recorded',
                          value: item.createdAt.length >= 10
                              ? item.createdAt.substring(0, 10)
                              : 'Recent',
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Full transcription',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: _isEditing
                                ? TextField(
                                    controller: _controller,
                                    maxLines: null,
                                    expands: true,
                                    decoration: const InputDecoration(
                                      border: InputBorder.none,
                                    ),
                                    style: TextStyle(
                                      fontSize: 16,
                                      height: 1.55,
                                      color: textPrimary,
                                    ),
                                  )
                                : SingleChildScrollView(
                                    child: SelectableText(
                                      _controller.text,
                                      style: TextStyle(
                                        fontSize: 16,
                                        height: 1.55,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Audio is processed ephemerally and not stored.',
                            style: TextStyle(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _isBusy
                        ? null
                        : () {
                            Clipboard.setData(
                                ClipboardData(text: _controller.text));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Copied to clipboard')),
                            );
                          },
                    child: const Text('Copy text'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _isBusy
                        ? null
                        : () {
                            if (_isEditing) {
                              _saveEdits();
                            } else {
                              setState(() => _isEditing = true);
                            }
                          },
                    child: Text(_isEditing ? 'Save changes' : 'Edit transcript'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _DetailMeta extends StatelessWidget {
  const _DetailMeta({
    required this.label,
    required this.value,
    required this.textPrimary,
    required this.textSecondary,
  });

  final String label;
  final String value;
  final Color textPrimary;
  final Color textSecondary;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: textSecondary)),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: textPrimary,
          ),
        ),
      ],
    );
  }
}
