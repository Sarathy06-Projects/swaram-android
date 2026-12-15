import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../recording/dictation_controller.dart';
import 'languages_controller.dart';

class LanguagesScreen extends ConsumerWidget {
  const LanguagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(languagePreferencesProvider);
    final controller = ref.read(languagePreferencesProvider.notifier);
    final dictation = ref.watch(dictationControllerProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? SvaramTheme.darkSurface : Colors.white;
    final softBg = isDark ? const Color(0xFF1A1B24) : const Color(0xFFF3F3F7);
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final isSessionActive = dictation.phase == DictationPhase.recording ||
        dictation.phase == DictationPhase.paused ||
        dictation.phase == DictationPhase.processing;
    final selectedCap = prefs.selectedCapability;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Speech & Language'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: _SyncStatusPill(state: prefs)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(
            'Choose how Svaram understands and writes your voice.',
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          if (isSessionActive) ...[
            _StatusNoticeCard(
              icon: Icons.mic_rounded,
              accent: SvaramTheme.warningOrange,
              title: 'Recording session active',
              message:
                  'Your current recording continues with its active settings. Changes here apply cleanly to your next recording session.',
            ),
            const SizedBox(height: 14),
          ],
          if (prefs.syncStatus == SpeechSyncStatus.offline ||
              prefs.syncStatus == SpeechSyncStatus.authError ||
              prefs.syncStatus == SpeechSyncStatus.unsupportedLanguage ||
              prefs.syncStatus == SpeechSyncStatus.syncError) ...[
            _StatusNoticeCard(
              icon: prefs.syncStatus == SpeechSyncStatus.offline
                  ? Icons.cloud_off_rounded
                  : (prefs.syncStatus == SpeechSyncStatus.authError
                      ? Icons.lock_outline_rounded
                      : Icons.info_outline_rounded),
              accent: prefs.syncStatus == SpeechSyncStatus.unsupportedLanguage
                  ? SvaramTheme.warningOrange
                  : (prefs.syncStatus == SpeechSyncStatus.offline
                      ? SvaramTheme.infoBlue
                      : SvaramTheme.dangerRed),
              title: switch (prefs.syncStatus) {
                SpeechSyncStatus.offline => 'Saved on device · Offline',
                SpeechSyncStatus.authError => 'Cloud sync paused',
                SpeechSyncStatus.unsupportedLanguage => 'Language configuration notice',
                _ => 'Sync issue',
              },
              message: prefs.syncMessage ??
                  'Your selection is saved locally on your phone.',
              actionLabel: prefs.hasPendingCloudSync &&
                      prefs.syncStatus != SpeechSyncStatus.unsupportedLanguage
                  ? 'Retry sync'
                  : null,
              onAction: prefs.hasPendingCloudSync
                  ? () => controller.retryCloudSync()
                  : null,
            ),
            const SizedBox(height: 14),
          ],
          if (prefs.isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          const _SectionHeader(title: 'Recognition language'),
          const SizedBox(height: 10),
          _ModeOptionCard(
            key: const Key('mode_auto_card'),
            selected: prefs.isAutoMode,
            icon: Icons.auto_awesome_rounded,
            title: 'Automatic detection',
            description:
                "Automatically recognize the language you're speaking.",
            surface: surface,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            onTap: () => controller.selectAutoMode(),
            expandedChild: prefs.isAutoMode
                ? _AutoModeDetails(
                    prefs: prefs,
                    softBg: softBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    onSelectAutoScript: controller.setWritingStyle,
                    onToggleHint: controller.toggleLanguageHint,
                    onClearHints: controller.clearLanguageHints,
                  )
                : null,
          ),
          const SizedBox(height: 12),
          _ModeOptionCard(
            key: const Key('mode_fixed_card'),
            selected: prefs.isFixedMode,
            icon: Icons.translate_rounded,
            title: 'Choose a language',
            description: 'Tell Svaram which language you normally speak.',
            surface: surface,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
            onTap: () => controller.selectFixedLanguage(prefs.lastFixedLanguage),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: prefs.isFixedMode
                ? Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final cap in kSpeechLanguages) ...[
                          _LanguageSelectionCard(
                            key: Key('lang_card_${cap.code}'),
                            capability: cap,
                            selected: prefs.preferredLanguage == cap.code,
                            savedWritingStyle:
                                prefs.perLanguageWritingPreferences[cap.code] ??
                                    'native',
                            surface: surface,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            onTap: () => controller.selectFixedLanguage(cap.code),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: prefs.showWritingStyleSection && selectedCap != null
                ? Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _WritingPreferenceSection(
                        key: ValueKey('writing_${selectedCap.code}'),
                        capability: selectedCap,
                        selectedStyle: prefs.writingStyle,
                        surface: surface,
                        softBg: softBg,
                        borderColor: borderColor,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        onSelectStyle: controller.setWritingStyle,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          if (prefs.isFixedMode && selectedCap?.code == 'ml') ...[
            const SizedBox(height: 12),
            _StatusNoticeCard(
              icon: Icons.verified_outlined,
              accent: SvaramTheme.infoBlue,
              title: 'Nova-3 Malayalam mode',
              message: selectedCap!.multilingualLimitationNote ??
                  'Malayalam runs directly on Deepgram Nova-3 monolingual mode.',
            ),
          ],
          const SizedBox(height: 22),
          const _SectionHeader(title: 'Transcript formatting'),
          const SizedBox(height: 10),
          Material(
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Smart punctuation'),
                  subtitle: const Text(
                    'Add periods, commas, and question marks automatically.',
                  ),
                  value: prefs.autoPunctuation,
                  activeThumbColor: SvaramTheme.primaryPurple,
                  onChanged: controller.setAutoPunctuation,
                ),
                Divider(height: 1, color: borderColor),
                SwitchListTile(
                  title: const Text('Auto-capitalization'),
                  subtitle: const Text(
                    'Capitalize sentence starts for English and Romanized text.',
                  ),
                  value: prefs.autoCapitalization,
                  activeThumbColor: SvaramTheme.primaryPurple,
                  onChanged: controller.setAutoCapitalization,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const _SectionHeader(title: 'Accuracy & vocabulary'),
          const SizedBox(height: 10),
          Material(
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (prefs.isFixedMode &&
                    (selectedCap?.supportsEnglishCodeSwitching ?? false)) ...[
                  SwitchListTile(
                    key: const Key('switch_code_switch_english'),
                    title: Text(
                      'Mixed English with ${selectedCap?.englishName ?? ''}',
                    ),
                    subtitle: const Text(
                      'Keep English words intact inside native speech. Turn off for pure single-language focus.',
                    ),
                    value: prefs.codeSwitchEnglish,
                    activeThumbColor: SvaramTheme.primaryPurple,
                    onChanged: controller.setCodeSwitchEnglish,
                  ),
                  Divider(height: 1, color: borderColor),
                ],
                SwitchListTile(
                  key: const Key('switch_indian_english_accent'),
                  title: const Text('Indian English tuning (en-IN)'),
                  subtitle: const Text(
                    'Improve accuracy for Indian accents, rupee/lakh figures, and local names.',
                  ),
                  value: prefs.indianEnglishAccent,
                  activeThumbColor: SvaramTheme.primaryPurple,
                  onChanged: controller.setIndianEnglishAccent,
                ),
                Divider(height: 1, color: borderColor),
                _CustomKeytermsCard(
                  keyterms: prefs.customKeyterms,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  borderColor: borderColor,
                  onAdd: controller.addCustomKeyterm,
                  onRemove: controller.removeCustomKeyterm,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.bubble_chart_outlined, size: 16, color: textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Both the floating microphone bubble and Svaram Keyboard automatically use these saved preferences.',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    );
  }
}

class _SyncStatusPill extends StatelessWidget {
  const _SyncStatusPill({required this.state});

  final LanguagePreferencesState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state.syncStatus) {
      SpeechSyncStatus.loading => ('Loading', SvaramTheme.infoBlue),
      SpeechSyncStatus.saving => ('Saving…', SvaramTheme.primaryPurple),
      SpeechSyncStatus.saved => (
          state.hasPendingCloudSync ? 'Saved on device' : 'Saved',
          SvaramTheme.successGreen,
        ),
      SpeechSyncStatus.offline => ('Offline · Saved', SvaramTheme.infoBlue),
      SpeechSyncStatus.authError => ('Local only', SvaramTheme.warningOrange),
      SpeechSyncStatus.unsupportedLanguage => ('Check notice', SvaramTheme.warningOrange),
      SpeechSyncStatus.syncError => ('Retry needed', SvaramTheme.dangerRed),
      SpeechSyncStatus.idle => (
          state.hasPendingCloudSync ? 'Pending sync' : 'Synced',
          state.hasPendingCloudSync
              ? SvaramTheme.warningOrange
              : SvaramTheme.successGreen,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _StatusNoticeCard extends StatelessWidget {
  const _StatusNoticeCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: const TextStyle(fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: accent,
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  const _ModeOptionCard({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.surface,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
    this.expandedChild,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final Color surface;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;
  final Widget? expandedChild;

  @override
  Widget build(BuildContext context) {
    final activeBorder =
        selected ? SvaramTheme.primaryPurple : borderColor;

    return Semantics(
      selected: selected,
      button: true,
      label: '$title. $description',
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: activeBorder,
                width: selected ? 1.8 : 1.0,
              ),
              color: selected
                  ? SvaramTheme.primaryPurple.withValues(alpha: 0.04)
                  : surface,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? SvaramTheme.primaryPurple.withValues(alpha: 0.14)
                            : borderColor.withValues(alpha: 0.35),
                      ),
                      child: Icon(
                        icon,
                        size: 20,
                        color: selected
                            ? SvaramTheme.primaryPurple
                            : textSecondary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            description,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SelectionRadioCircle(selected: selected),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: expandedChild ?? const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AutoModeDetails extends StatelessWidget {
  const _AutoModeDetails({
    required this.prefs,
    required this.softBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onSelectAutoScript,
    required this.onToggleHint,
    required this.onClearHints,
  });

  final LanguagePreferencesState prefs;
  final Color softBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final ValueChanged<String> onSelectAutoScript;
  final ValueChanged<String> onToggleHint;
  final VoidCallback onClearHints;

  @override
  Widget build(BuildContext context) {
    final hintCaps =
        kSpeechLanguages.where((c) => c.supportsNova3MultilingualHint).toList();
    final mlCap = kSpeechLanguages.firstWhere((c) => c.code == 'ml');

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: softBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Default output script for supported Indian languages',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _CompactChoiceChip(
                    key: const Key('auto_script_native'),
                    label: 'Native script',
                    selected: prefs.writingStyle == 'native',
                    onTap: () => onSelectAutoScript('native'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _CompactChoiceChip(
                    key: const Key('auto_script_romanized'),
                    label: 'Romanized (Indian)',
                    selected: prefs.writingStyle == 'romanized',
                    onTap: () => onSelectAutoScript('romanized'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              prefs.writingStyle == 'romanized'
                  ? 'Transliterates detected Tamil, Telugu, Kannada, Malayalam & Hindi into Latin script without translating. Other detected languages keep their native script.'
                  : 'Displays each detected language in its recognized native script.',
              style: TextStyle(fontSize: 11.5, height: 1.35, color: textSecondary),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Optional language hints',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                if (prefs.preferredLanguageHints.isNotEmpty)
                  GestureDetector(
                    onTap: onClearHints,
                    child: const Text(
                      'Reset all',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: SvaramTheme.primaryPurple,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              prefs.preferredLanguageHints.isEmpty
                  ? 'Unrestricted Nova-3 multilingual detection across speech turns.'
                  : 'Biases detection toward your checked languages without blocking switching.',
              style: TextStyle(fontSize: 11.5, color: textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cap in hintCaps)
                  FilterChip(
                    key: Key('hint_chip_${cap.code}'),
                    label: Text(
                      cap.code == 'en'
                          ? 'English'
                          : '${cap.englishName} (${cap.nativeName})',
                    ),
                    selected: prefs.preferredLanguageHints.contains(cap.code),
                    selectedColor:
                        SvaramTheme.primaryPurple.withValues(alpha: 0.16),
                    checkmarkColor: SvaramTheme.primaryPurple,
                    onSelected: (_) => onToggleHint(cap.code),
                  ),
                ActionChip(
                  key: const Key('hint_chip_ml_info'),
                  avatar: Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: textSecondary,
                  ),
                  label: Text('${mlCap.englishName} (Fixed only)'),
                  onPressed: () => onToggleHint('ml'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageSelectionCard extends StatelessWidget {
  const _LanguageSelectionCard({
    super.key,
    required this.capability,
    required this.selected,
    required this.savedWritingStyle,
    required this.surface,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  final LanguageCapability capability;
  final bool selected;
  final String savedWritingStyle;
  final Color surface;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeBorder = selected ? SvaramTheme.primaryPurple : borderColor;

    return Semantics(
      selected: selected,
      button: true,
      label: '${capability.englishName}, ${capability.nativeName}',
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: activeBorder,
                width: selected ? 1.8 : 1.0,
              ),
              color: selected
                  ? SvaramTheme.primaryPurple.withValues(alpha: 0.05)
                  : surface,
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? SvaramTheme.primaryPurple
                        : borderColor.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    capability.code.toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: selected ? Colors.white : textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        capability.englishName,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        capability.code == 'en'
                            ? 'English'
                            : capability.nativeName,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (capability.supportsWritingStyle && savedWritingStyle == 'romanized')
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: SvaramTheme.primaryPurple.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        capability.code == 'ta' ? 'Tanglish' : 'Romanized',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: SvaramTheme.primaryPurple,
                        ),
                      ),
                    ),
                  ),
                _SelectionRadioCircle(selected: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WritingPreferenceSection extends StatelessWidget {
  const _WritingPreferenceSection({
    super.key,
    required this.capability,
    required this.selectedStyle,
    required this.surface,
    required this.softBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onSelectStyle,
  });

  final LanguageCapability capability;
  final String selectedStyle;
  final Color surface;
  final Color softBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final ValueChanged<String> onSelectStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          capability.selectionPrompt,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Output script formatting only — your spoken ${capability.englishName}, English words, numbers, and punctuation stay preserved without translation.',
          style: TextStyle(fontSize: 12.5, height: 1.35, color: textSecondary),
        ),
        const SizedBox(height: 12),
        _WritingOptionCard(
          key: Key('writing_native_${capability.code}'),
          selected: selectedStyle == 'native',
          title: '${capability.nativeName} · Native script',
          example: capability.nativeExample ?? '',
          mixedExample: capability.mixedNativeExample ?? '',
          surface: surface,
          softBg: softBg,
          borderColor: borderColor,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          onTap: () => onSelectStyle('native'),
        ),
        const SizedBox(height: 10),
        _WritingOptionCard(
          key: Key('writing_romanized_${capability.code}'),
          selected: selectedStyle == 'romanized',
          title: capability.romanizedLabel ?? 'Romanized',
          example: capability.romanizedExample ?? '',
          mixedExample: capability.mixedRomanizedExample ?? '',
          surface: surface,
          softBg: softBg,
          borderColor: borderColor,
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          onTap: () => onSelectStyle('romanized'),
        ),
      ],
    );
  }
}

class _WritingOptionCard extends StatelessWidget {
  const _WritingOptionCard({
    super.key,
    required this.selected,
    required this.title,
    required this.example,
    required this.mixedExample,
    required this.surface,
    required this.softBg,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String example;
  final String mixedExample;
  final Color surface;
  final Color softBg;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeBorder = selected ? SvaramTheme.primaryPurple : borderColor;

    return Semantics(
      selected: selected,
      button: true,
      label: title,
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: activeBorder,
                width: selected ? 1.8 : 1.0,
              ),
              color: selected
                  ? SvaramTheme.primaryPurple.withValues(alpha: 0.05)
                  : surface,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    _SelectionRadioCircle(selected: selected),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: softBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        example,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: textPrimary,
                        ),
                      ),
                      if (mixedExample.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Mixed speech: $mixedExample',
                          style: TextStyle(
                            fontSize: 12,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactChoiceChip extends StatelessWidget {
  const _CompactChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? SvaramTheme.primaryPurple
          : SvaramTheme.primaryPurple.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : SvaramTheme.primaryPurple,
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionRadioCircle extends StatelessWidget {
  const _SelectionRadioCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? SvaramTheme.primaryPurple : Colors.transparent,
        border: Border.all(
          color: selected
              ? SvaramTheme.primaryPurple
              : SvaramTheme.textSecondary.withValues(alpha: 0.45),
          width: 1.8,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
          : null,
    );
  }
}

class _CustomKeytermsCard extends StatefulWidget {
  const _CustomKeytermsCard({
    required this.keyterms,
    required this.textPrimary,
    required this.textSecondary,
    required this.borderColor,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> keyterms;
  final Color textPrimary;
  final Color textSecondary;
  final Color borderColor;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;

  @override
  State<_CustomKeytermsCard> createState() => _CustomKeytermsCardState();
}

class _CustomKeytermsCardState extends State<_CustomKeytermsCard> {
  final TextEditingController _inputController = TextEditingController();

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    widget.onAdd(text);
    _inputController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Custom vocabulary',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: widget.textPrimary,
                  ),
                ),
              ),
              Text(
                '${widget.keyterms.length}/50',
                style: TextStyle(
                  fontSize: 12,
                  color: widget.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Add names, brands, or jargon to boost Deepgram Nova-3 recognition across all languages.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: widget.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('keyterm_input_field'),
                  controller: _inputController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: 'e.g. Sarathy, Svaram, Bengaluru',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: widget.borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: widget.borderColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('keyterm_add_button'),
                onPressed: widget.keyterms.length >= 50 ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: SvaramTheme.primaryPurple,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Add'),
              ),
            ],
          ),
          if (widget.keyterms.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final term in widget.keyterms)
                  InputChip(
                    label: Text(term),
                    deleteIcon: const Icon(Icons.close_rounded, size: 16),
                    onDeleted: () => widget.onRemove(term),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
