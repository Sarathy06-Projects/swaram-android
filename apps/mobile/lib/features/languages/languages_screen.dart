import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import '../../shared/widgets/menu_style.dart';
import '../recording/dictation_controller.dart';
import 'languages_controller.dart';

class LanguagesScreen extends ConsumerStatefulWidget {
  const LanguagesScreen({super.key});

  @override
  ConsumerState<LanguagesScreen> createState() => _LanguagesScreenState();
}

class _LanguagesScreenState extends ConsumerState<LanguagesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _keytermController = TextEditingController();
  String _query = '';
  bool _showAdvancedAccuracy = false;

  @override
  void dispose() {
    _searchController.dispose();
    _keytermController.dispose();
    super.dispose();
  }

  List<LanguageCapability> _filterLanguages(List<LanguageCapability> source) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source.where((lang) {
      return lang.englishName.toLowerCase().contains(q) ||
          lang.nativeName.toLowerCase().contains(q) ||
          lang.code.toLowerCase().contains(q) ||
          (lang.romanizedShortName?.toLowerCase().contains(q) ?? false);
    }).toList(growable: false);
  }

  void _submitKeyterm(LanguagePreferencesController ctrl) {
    final text = _keytermController.text.trim();
    if (text.isEmpty) return;
    ctrl.addCustomKeyterm(text);
    _keytermController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(languagePreferencesProvider);
    final ctrl = ref.read(languagePreferencesProvider.notifier);
    final dictation = ref.watch(dictationControllerProvider);

    final isDark = context.menuDark;
    final cardColor = context.surface;
    final borderColor = context.line;
    final dividerColor = context.line;
    final textPrimary = context.ink;
    final textSecondary = context.muted;

    final romanizedList = _filterLanguages(kRomanizedLanguages);
    final otherList = _filterLanguages(kOtherLanguages);

    final bool hasStandaloneMixed = prefs.isAutoMode &&
        prefs.preferredLanguageHints.any(
          (code) => !(findSpeechLanguage(code)?.supportsNova3MultilingualHint ??
              true),
        );

    return SvaramAmbientScaffold(
      backgroundColor: menuBackground,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _HeaderBar(
              title: 'Languages',
              syncStatus: prefs.syncStatus,
              isDark: isDark,
              cardColor: cardColor,
              borderColor: borderColor,
              textPrimary: textPrimary,
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
            Expanded(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  _SearchPill(
                    controller: _searchController,
                    query: _query,
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    isDark: isDark,
                    onChanged: (value) => setState(() => _query = value),
                    onClear: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
                  const SizedBox(height: 16),
                  if (dictation.isSessionActive) ...[
                    _InlineNoticeBanner(
                      icon: Icons.mic_rounded,
                      color: SvaramTheme.warningOrange,
                      message:
                          'Recording session active — updated settings apply after this recording ends.',
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (prefs.syncMessage != null &&
                      (prefs.syncStatus == SpeechSyncStatus.offline ||
                          prefs.syncStatus == SpeechSyncStatus.authError ||
                          prefs.syncStatus ==
                              SpeechSyncStatus.unsupportedLanguage ||
                          prefs.syncStatus == SpeechSyncStatus.syncError)) ...[
                    _InlineNoticeBanner(
                      icon: prefs.syncStatus == SpeechSyncStatus.offline
                          ? Icons.cloud_off_rounded
                          : Icons.info_outline_rounded,
                      color: prefs.syncStatus ==
                                  SpeechSyncStatus.unsupportedLanguage ||
                              prefs.syncStatus == SpeechSyncStatus.offline
                          ? SvaramTheme.warningOrange
                          : SvaramTheme.dangerRed,
                      message: prefs.syncMessage!,
                      actionLabel: prefs.hasPendingCloudSync ? 'Retry' : null,
                      onAction: prefs.hasPendingCloudSync
                          ? ctrl.retryCloudSync
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  _MultilingualModeCard(
                    enabled: prefs.isAutoMode,
                    selectedCount: prefs.preferredLanguageHints.length,
                    selectedFixedLanguage: prefs.selectedCapability,
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    isDark: isDark,
                    onChanged: ctrl.setMultilingualMode,
                  ),
                  const SizedBox(height: 16),
                  _InlineNoticeBanner(
                    icon: LucideIcons.lightbulb,
                    color: SvaramTheme.primaryBlue,
                    message:
                        'Writing style changes the text after recognition. Romanization is approximate. For single-language models such as Malayalam, turn off multilingual mode.',
                  ),
                  if (romanizedList.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeading(
                      title: 'ROMANIZED SUPPORTED LANGUAGE',
                      badge:
                          const MenuBadge('Mixed script', tone: MenuTone.gold),
                      color: textSecondary,
                    ),
                    const SizedBox(height: 8),
                    _GroupedCard(
                      cardColor: cardColor,
                      borderColor: borderColor,
                      isDark: isDark,
                      children: [
                        for (int i = 0; i < romanizedList.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: dividerColor,
                            ),
                          _LanguageRow(
                            language: romanizedList[i],
                            selected:
                                prefs.isLanguageSelected(romanizedList[i].code),
                            style:
                                prefs.styleForLanguage(romanizedList[i].code),
                            standaloneNote: hasStandaloneMixed &&
                                !romanizedList[i]
                                    .supportsNova3MultilingualHint &&
                                prefs.isLanguageSelected(romanizedList[i].code),
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            onToggleLanguage: () => ctrl
                                .toggleSelectedLanguage(romanizedList[i].code),
                            onSelectStyle: (newStyle) =>
                                ctrl.setLanguageWritingStyle(
                                    romanizedList[i].code, newStyle),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (otherList.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeading(
                      title: 'ALL DEEPGRAM SUPPORTED LANGUAGES',
                      color: textSecondary,
                    ),
                    const SizedBox(height: 8),
                    _GroupedCard(
                      cardColor: cardColor,
                      borderColor: borderColor,
                      isDark: isDark,
                      children: [
                        for (int i = 0; i < otherList.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: dividerColor,
                            ),
                          _LanguageRow(
                            language: otherList[i],
                            selected:
                                prefs.isLanguageSelected(otherList[i].code),
                            standaloneNote: hasStandaloneMixed &&
                                !otherList[i].supportsNova3MultilingualHint &&
                                prefs.isLanguageSelected(otherList[i].code),
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            mixedEnglish: prefs.isAutoMode &&
                                otherList[i].code == 'en' &&
                                prefs.isLanguageSelected('en') &&
                                prefs.preferredLanguageHints
                                    .any((code) => code != 'en'),
                            onToggleLanguage: () =>
                                ctrl.toggleSelectedLanguage(otherList[i].code),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (romanizedList.isEmpty && otherList.isEmpty) ...[
                    const SizedBox(height: 28),
                    Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 36,
                            color: textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No languages match "$_query"',
                            style: TextStyle(
                              fontSize: 14,
                              color: textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _AccuracyAndVocabularySection(
                    expanded: _showAdvancedAccuracy,
                    prefs: prefs,
                    ctrl: ctrl,
                    keytermController: _keytermController,
                    onSubmitKeyterm: () => _submitKeyterm(ctrl),
                    onToggleExpanded: () => setState(
                      () => _showAdvancedAccuracy = !_showAdvancedAccuracy,
                    ),
                    cardColor: cardColor,
                    borderColor: borderColor,
                    dividerColor: dividerColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.title,
    required this.syncStatus,
    required this.isDark,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.onBack,
  });

  final String title;
  final SpeechSyncStatus syncStatus;
  final bool isDark;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        children: [
          Material(
            color: cardColor,
            shape: const CircleBorder(),
            elevation: isDark ? 0 : 1,
            shadowColor: Colors.black.withValues(alpha: 0.08),
            child: InkWell(
              key: const Key('languages_back_button'),
              customBorder: const CircleBorder(),
              onTap: onBack,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor),
                ),
                child: Icon(
                  LucideIcons.arrowLeft,
                  size: 20,
                  color: textPrimary,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: menuText(22, FontWeight.w800, color: textPrimary),
            ),
          ),
          SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: syncStatus == SpeechSyncStatus.saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: SvaramTheme.primaryBlue,
                      ),
                    )
                  : syncStatus == SpeechSyncStatus.saved
                      ? const Icon(
                          Icons.cloud_done_rounded,
                          size: 18,
                          color: SvaramTheme.successGreen,
                        )
                      : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.controller,
    required this.query,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.isDark,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final bool isDark;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 46),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: TextField(
        key: const Key('languages_search_field'),
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontSize: 14, color: textPrimary),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          prefixIconConstraints:
              const BoxConstraints(minWidth: 44, minHeight: 44),
          suffixIconConstraints: const BoxConstraints(minHeight: 44),
          hintText: 'Search languages...',
          hintStyle: TextStyle(fontSize: 14, color: textSecondary),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 20,
            color: textSecondary,
          ),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  onPressed: onClear,
                  icon: Icon(
                    LucideIcons.x,
                    size: 18,
                    color: textSecondary,
                  ),
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

class _MultilingualModeCard extends StatelessWidget {
  const _MultilingualModeCard({
    required this.enabled,
    required this.selectedCount,
    required this.selectedFixedLanguage,
    required this.cardColor,
    required this.borderColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.isDark,
    required this.onChanged,
  });

  final bool enabled;
  final int selectedCount;
  final LanguageCapability? selectedFixedLanguage;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final bool isDark;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MenuIcon(LucideIcons.languages, MenuTone.purple),
              const SizedBox(width: 12),
              Expanded(
                  child: Text('Multilingual mode',
                      style:
                          menuText(16, FontWeight.w600, color: textPrimary))),
              const SizedBox(width: 8),
              Switch.adaptive(
                key: const Key('switch_multilingual_mode'),
                value: enabled,
                activeThumbColor: Colors.white,
                activeTrackColor:
                    isDark ? SvaramTheme.primaryBlue : SvaramTheme.textPrimary,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: isDark
                    ? SvaramTheme.darkSurfaceElevated
                    : const Color(0xFFD5D9E2),
                onChanged: onChanged,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            enabled
                ? 'Select the languages you expect, including English if you mix it in. These hints do not restrict what Swaram can hear.'
                : 'Select one language. Turn on multilingual mode to mix supported languages.',
            style: TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: textSecondary,
            ),
          ),
          if (enabled && selectedCount == 0) ...[
            const SizedBox(height: 8),
            Text(
              'No hints selected. Swaram will detect languages automatically.',
              style: TextStyle(
                fontSize: 12,
                color: SvaramTheme.infoBlue,
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else if (!enabled && selectedFixedLanguage != null) ...[
            const SizedBox(height: 8),
            Text(
              'Single-language mode: Transcribing ${selectedFixedLanguage!.englishName} only.',
              style: TextStyle(
                fontSize: 12,
                color: SvaramTheme.infoBlue,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.color, this.badge});
  final String title;
  final Color color;
  final Widget? badge;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            Text(title, style: menuText(12, FontWeight.w600, color: color)),
            if (badge != null) badge!,
          ],
        ),
      );
}

class _GroupedCard extends StatelessWidget {
  const _GroupedCard({
    required this.cardColor,
    required this.borderColor,
    required this.isDark,
    required this.children,
  });

  final Color cardColor;
  final Color borderColor;
  final bool isDark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.language,
    required this.selected,
    required this.onToggleLanguage,
    required this.standaloneNote,
    required this.textPrimary,
    required this.textSecondary,
    this.mixedEnglish = false,
    this.style,
    this.onSelectStyle,
  });

  final LanguageCapability language;
  final bool selected, standaloneNote, mixedEnglish;
  final Color textPrimary, textSecondary;
  final VoidCallback onToggleLanguage;
  final String? style;
  final ValueChanged<String>? onSelectStyle;

  @override
  Widget build(BuildContext context) {
    final subtitle = mixedEnglish
        ? 'Included as a language hint'
        : style == 'romanized'
            ? '${language.nativeName} · Romanized'
            : language.nativeName.toLowerCase() !=
                    language.englishName.toLowerCase()
                ? language.nativeName
                : null;
    final trailing = style != null
        ? _WritingStyleMenu(
            language: language, style: style!, onSelected: onSelectStyle!)
        : mixedEnglish
            ? const MenuBadge('Hint', tone: MenuTone.green)
            : !language.supportsNova3MultilingualHint
                ? const MenuBadge('Single-lang')
                : null;
    return Semantics(
      selected: selected,
      child: InkWell(
        key: Key('lang_row_${language.code}'),
        onTap: onToggleLanguage,
        child: Container(
          constraints: const BoxConstraints(minHeight: 70),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: LayoutBuilder(builder: (context, constraints) {
            final stack = constraints.maxWidth <
                248 * MediaQuery.textScalerOf(context).scale(12) / 12;
            return Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? textPrimary : null,
                  border: selected
                      ? null
                      : Border.all(color: context.line, width: 2),
                ),
                child: selected
                    ? Icon(LucideIcons.check, size: 15, color: context.surface)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(language.englishName,
                      style: menuText(16, FontWeight.w600, color: textPrimary)),
                  if (subtitle != null)
                    Text(subtitle,
                        style: menuText(12, FontWeight.w500,
                            color: textSecondary)),
                  if (standaloneNote)
                    Text('Remove this hint or turn off multilingual mode.',
                        style: menuText(12, FontWeight.w500,
                            color: MenuTone.gold.foreground)),
                  if (stack && trailing != null) ...[
                    const SizedBox(height: 4),
                    trailing,
                  ],
                ],
              )),
              if (!stack && trailing != null) ...[
                const SizedBox(width: 8),
                trailing,
              ],
            ]);
          }),
        ),
      ),
    );
  }
}

class _WritingStyleMenu extends StatelessWidget {
  const _WritingStyleMenu(
      {required this.language, required this.style, required this.onSelected});
  final LanguageCapability language;
  final String style;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final name = language.romanizedShortName ?? 'Romanized';
    final romanized = style == 'romanized';
    final tone = romanized ? MenuTone.blue : MenuTone.gray;
    return PopupMenuButton<String>(
      key: Key('style_dropdown_${language.code}'),
      tooltip: 'Writing style for ${language.englishName}',
      initialValue: style,
      color: context.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.line)),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final option in ['native', 'romanized'])
          PopupMenuItem(
            value: option,
            child: Row(children: [
              Expanded(
                  child: Text(
                      option == 'native'
                          ? 'Native (${language.nativeName})'
                          : name,
                      style: menuText(14,
                          style == option ? FontWeight.w600 : FontWeight.w400,
                          color: context.ink))),
              if (style == option) const Icon(LucideIcons.check, size: 16),
            ]),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                  color: tone.background,
                  borderRadius: BorderRadius.circular(24)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                    child: Text(romanized ? name : 'Native',
                        style: menuText(12, FontWeight.w600,
                            color: tone.foreground))),
                const SizedBox(width: 4),
                Icon(LucideIcons.chevronDown, size: 14, color: tone.foreground),
              ]),
            )),
      ),
    );
  }
}

class _InlineNoticeBanner extends StatelessWidget {
  const _InlineNoticeBanner({
    required this.icon,
    required this.color,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tip = icon == LucideIcons.lightbulb;
    final ink = tip ? MenuTone.blue.foreground : color;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tip ? MenuTone.blue.background : color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
        border: tip ? null : Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: ink),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: menuText(14, FontWeight.w500, color: ink),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccuracyAndVocabularySection extends StatelessWidget {
  const _AccuracyAndVocabularySection({
    required this.expanded,
    required this.prefs,
    required this.ctrl,
    required this.keytermController,
    required this.onSubmitKeyterm,
    required this.onToggleExpanded,
    required this.cardColor,
    required this.borderColor,
    required this.dividerColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.isDark,
  });

  final bool expanded;
  final LanguagePreferencesState prefs;
  final LanguagePreferencesController ctrl;
  final TextEditingController keytermController;
  final VoidCallback onSubmitKeyterm;
  final VoidCallback onToggleExpanded;
  final Color cardColor;
  final Color borderColor;
  final Color dividerColor;
  final Color textPrimary;
  final Color textSecondary;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GroupedCard(
          cardColor: cardColor,
          borderColor: borderColor,
          isDark: isDark,
          children: [
            InkWell(
              key: const Key('accuracy_vocabulary_toggle'),
              onTap: onToggleExpanded,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 19,
                      color: SvaramTheme.primaryBlue,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Accuracy & vocabulary',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            'Indian English tuning, punctuation & custom names',
                            style:
                                TextStyle(fontSize: 12, color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: textSecondary,
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(height: 1, thickness: 1, color: dividerColor),
              SwitchListTile(
                key: const Key('switch_indian_english_accent'),
                title: Text(
                  'Indian English tuning (en-IN)',
                  style: TextStyle(fontSize: 14.5, color: textPrimary),
                ),
                subtitle: Text(
                  'Applies to single-language English recognition.',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
                value: prefs.indianEnglishAccent,
                onChanged: ctrl.setIndianEnglishAccent,
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              SwitchListTile(
                title: Text(
                  'Mix English words naturally',
                  style: TextStyle(fontSize: 14.5, color: textPrimary),
                ),
                subtitle: const Text(
                  'Adds English as a multilingual hint. Recognized English words are always kept.',
                ),
                value: prefs.isAutoMode && prefs.isLanguageSelected('en'),
                onChanged: prefs.isAutoMode ? ctrl.setCodeSwitchEnglish : null,
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              SwitchListTile(
                title: Text(
                  'Smart punctuation & formatting',
                  style: TextStyle(fontSize: 14.5, color: textPrimary),
                ),
                value: prefs.autoPunctuation,
                onChanged: ctrl.setAutoPunctuation,
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              SwitchListTile(
                title: Text(
                  'Auto-capitalization',
                  style: TextStyle(fontSize: 14.5, color: textPrimary),
                ),
                value: prefs.autoCapitalization,
                onChanged: ctrl.setAutoCapitalization,
              ),
              Divider(height: 1, thickness: 1, color: dividerColor),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Custom words & names',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('keyterm_input_field'),
                            controller: keytermController,
                            onSubmitted: (_) => onSubmitKeyterm(),
                            decoration: InputDecoration(
                              hintText: 'Add name, brand or technical word',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: borderColor),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('keyterm_add_button'),
                          onPressed: onSubmitKeyterm,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(64, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                    if (prefs.customKeyterms.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final term in prefs.customKeyterms)
                            InputChip(
                              label: Text(term),
                              onDeleted: () => ctrl.removeCustomKeyterm(term),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
