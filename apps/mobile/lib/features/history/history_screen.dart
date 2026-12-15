import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/svaram_loaders.dart';
import '../usage/usage_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(transcriptHistoryProvider);
    final usage = ref.watch(usageSummaryProvider).valueOrNull ??
        const UsageSummaryModel.freeDefaults();
    final isFreePlan = usage.planName != 'Pro';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final allItems = historyAsync.valueOrNull ?? const <TranscriptItem>[];
    final items = _query.trim().isEmpty
        ? allItems
        : allItems
            .where((item) => item.transcriptText
                .toLowerCase()
                .contains(_query.trim().toLowerCase()))
            .toList();

    return SvaramAmbientScaffold(
      appBar: AppBar(title: const Text('Transcript history')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search transcripts...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                filled: true,
                fillColor: cardColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
            ),
          ),
          if (isFreePlan)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: SvaramTheme.primaryBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: SvaramTheme.primaryBlue.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: SvaramTheme.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Free account stores your last 5 transcripts; older ones are permanently deleted.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/subscription'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Pro'),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: historyAsync.isLoading
                ? const SvaramSkeletonList(
                    loadingLabel: 'Loading your recent transcripts...',
                  )
                : items.isEmpty
                    ? Center(
                        child: Text(
                          _query.isEmpty
                              ? 'No transcriptions yet.'
                              : 'No matching transcripts.',
                          style: TextStyle(color: textSecondary),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async {
                          ref.invalidate(transcriptHistoryProvider);
                          await ref.read(transcriptHistoryProvider.future).catchError((_) => const <TranscriptItem>[]);
                        },
                        child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () =>
                                context.push('/history/${item.id}', extra: item),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: cardColor,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: borderColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.transcriptText,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 1.45,
                                      fontWeight: FontWeight.w500,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: SvaramTheme.primaryBlue
                                              .withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        child: Text(
                                          item.detectedLanguage ?? item.language,
                                          style: const TextStyle(
                                            color: SvaramTheme.primaryBlue,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${item.audioDurationSeconds}s',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: textSecondary,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: Icon(
                                          Icons.copy_rounded,
                                          size: 18,
                                          color: textSecondary,
                                        ),
                                        onPressed: () {
                                          Clipboard.setData(
                                            ClipboardData(text: item.transcriptText),
                                          );
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Copied to clipboard'),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}
