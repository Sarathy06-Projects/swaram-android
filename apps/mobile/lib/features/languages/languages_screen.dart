import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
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

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : SvaramTheme.surfaceWhite;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : const Color(0xFFE9E9F0);
    final dividerColor =
        isDark ? SvaramTheme.darkBorder : const Color(0xFFF0F0F5);
    final textPrimary =
        isDark ? SvaramTheme.darkTextPrimary : SvaramTheme.textPrimary;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final romanizedList = _filterLanguages(kRomanizedLanguages);
    final otherList = _filterLanguages(kOtherLanguages);

    final bool hasStandaloneMixed = prefs.isAutoMode &&
        prefs.preferredLanguageHints.where((c) => c != 'en').length > 1 &&
        prefs.preferredLanguageHints.any(
          (code) => !(findSpeechLanguage(code)?.supportsNova3MultilingualHint ?? true),
        );

    return SvaramAmbientScaffold(
      body: Column(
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
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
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
                    const SizedBox(height: 12),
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
                      actionLabel:
                          prefs.hasPendingCloudSync ? 'Retry' : null,
                      onAction:
                          prefs.hasPendingCloudSync ? ctrl.retryCloudSync : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _MultilingualModeCard(
                    enabled: prefs.isAutoMode,
                    selectedCount: prefs.preferredLanguageHints.length,
                    selectedFixedLanguage: prefs.selectedCapability,
                    codeSwitchEnglish: prefs.codeSwitchEnglish,
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    isDark: isDark,
                    onChanged: ctrl.setMultilingualMode,
                  ),
                  const SizedBox(height: 12),
                  _InlineNoticeBanner(
                    icon: Icons.tips_and_updates_outlined,
                    color: SvaramTheme.primaryBlue,
                    message:
                        'Choose only the languages you speak. A standalone language replaces other non-English selections. English words are kept when recognized.',
                  ),
                  if (romanizedList.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeading(
                      title: 'Romanized Supported Language',
                      color: textSecondary,
                    ),
                    const SizedBox(height: 10),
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
                          _RomanizedLanguageRow(
                            language: romanizedList[i],
                            selected:
                                prefs.isLanguageSelected(romanizedList[i].code),
                            style: prefs.styleForLanguage(romanizedList[i].code),
                            standaloneNote: hasStandaloneMixed &&
                                !romanizedList[i].supportsNova3MultilingualHint &&
                                prefs.isLanguageSelected(romanizedList[i].code),
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            cardColor: cardColor,
                            borderColor: borderColor,
                            isDark: isDark,
                            onToggleLanguage: () =>
                                ctrl.toggleSelectedLanguage(romanizedList[i].code),
                            onSelectStyle: (newStyle) => ctrl
                                .setLanguageWritingStyle(romanizedList[i].code, newStyle),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (otherList.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeading(
                      title: 'All Deepgram Supported Languages',
                      color: textSecondary,
                    ),
                    const SizedBox(height: 10),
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
                          _OtherLanguageRow(
                            language: otherList[i],
                            selected:
                                prefs.isLanguageSelected(otherList[i].code),
                            standaloneMixed: hasStandaloneMixed &&
                                !otherList[i].supportsNova3MultilingualHint &&
                                prefs.isLanguageSelected(otherList[i].code),
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            onTap: () =>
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
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor),
                ),
                child: Icon(
                  Icons.arrow_back_rounded,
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
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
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
      height: 50,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: TextField(
        key: const Key('languages_search_field'),
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontSize: 15, color: textPrimary),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search languages...',
          hintStyle: TextStyle(fontSize: 15, color: textSecondary),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: textSecondary,
          ),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  onPressed: onClear,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: textSecondary,
                  ),
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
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
    required this.codeSwitchEnglish,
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
  final bool codeSwitchEnglish;
  final Color cardColor;
  final Color borderColor;
  final Color textPrimary;
  final Color textSecondary;
  final bool isDark;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Multilingual mode',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ),
              Switch.adaptive(
                key: const Key('switch_multilingual_mode'),
                value: enabled,
                activeThumbColor: Colors.white,
                activeTrackColor:
                    isDark ? SvaramTheme.primaryBlue : SvaramTheme.textPrimary,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor:
                    isDark ? SvaramTheme.darkSurfaceElevated : const Color(0xFFD5D9E2),
                onChanged: onChanged,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            codeSwitchEnglish
                ? 'Choose the languages you speak. Swaram also listens for English words when you mix languages.'
                : 'Choose the languages you speak. Add English to the selection for mixed speech.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: textSecondary,
            ),
          ),
          if (enabled && selectedCount == 0) ...[
            const SizedBox(height: 8),
            Text(
              'Auto-detecting all supported languages. Select languages below to limit recognition.',
              style: TextStyle(
                fontSize: 12,
                color: SvaramTheme.infoBlue,
                fontWeight: FontWeight.w500,
              ),
            ),
          ] else if (!enabled && selectedFixedLanguage != null) ...[
            const SizedBox(height: 8),
            Text(
              selectedFixedLanguage!.code == 'en'
                  ? 'Single-language mode: Transcribing English only.'
                  : (codeSwitchEnglish &&
                          selectedFixedLanguage!.supportsEnglishCodeSwitching
                      ? 'Transcribing ${selectedFixedLanguage!.englishName} + English only.'
                      : codeSwitchEnglish
                          ? '${selectedFixedLanguage!.englishName} uses a standalone model. English recognition may vary.'
                          : 'Single-language mode: Transcribing ${selectedFixedLanguage!.englishName} only.'),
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
  const _SectionHeading({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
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
        borderRadius: BorderRadius.circular(22),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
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

class _SelectionCircle extends StatelessWidget {
  const _SelectionCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    const activeBlue = Color(0xFF3A94E8);
    if (selected) {
      return const Icon(
        Icons.check_circle_outline_rounded,
        size: 22,
        color: activeBlue,
      );
    }
    return Container(
      width: 20,
      height: 20,
      margin: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFC8C8D4), width: 1.5),
      ),
    );
  }
}

class _RomanizedLanguageRow extends StatelessWidget {
  const _RomanizedLanguageRow({
    required this.language,
    required this.selected,
    required this.style,
    required this.standaloneNote,
    required this.textPrimary,
    required this.textSecondary,
    required this.cardColor,
    required this.borderColor,
    required this.isDark,
    required this.onToggleLanguage,
    required this.onSelectStyle,
  });

  final LanguageCapability language;
  final bool selected;
  final String style;
  final bool standaloneNote;
  final Color textPrimary;
  final Color textSecondary;
  final Color cardColor;
  final Color borderColor;
  final bool isDark;
  final VoidCallback onToggleLanguage;
  final ValueChanged<String> onSelectStyle;

  @override
  Widget build(BuildContext context) {
    final romanizedName = language.romanizedShortName ?? 'Romanized';
    final currentLabel = style == 'romanized' ? romanizedName : 'Native';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: Key('lang_row_${language.code}'),
              borderRadius: BorderRadius.circular(12),
              onTap: onToggleLanguage,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    _SelectionCircle(selected: selected),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            language.englishName,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight:
                                  selected ? FontWeight.w500 : FontWeight.w400,
                              color: textPrimary,
                            ),
                          ),
                          if (standaloneNote) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Uses a standalone model. English recognition may vary.',
                              style: TextStyle(
                                fontSize: 11,
                                color: SvaramTheme.warningOrange,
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
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            key: Key('style_dropdown_${language.code}'),
            initialValue: style,
            color: cardColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: borderColor),
            ),
            onSelected: onSelectStyle,
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'native',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Native (${language.nativeName})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: style == 'native'
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: textPrimary,
                      ),
                    ),
                    if (style == 'native')
                      const Padding(
                        padding: EdgeInsets.only(left: 10),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Color(0xFF3A94E8),
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'romanized',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      romanizedName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: style == 'romanized'
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: textPrimary,
                      ),
                    ),
                    if (style == 'romanized')
                      const Padding(
                        padding: EdgeInsets.only(left: 10),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Color(0xFF3A94E8),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: style == 'romanized'
                    ? const Color(0xFF3A94E8).withValues(alpha: 0.08)
                    : (isDark
                        ? SvaramTheme.darkBackground
                        : const Color(0xFFFCFCFE)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: style == 'romanized'
                      ? const Color(0xFF3A94E8).withValues(alpha: 0.45)
                      : borderColor,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    currentLabel,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: style == 'romanized'
                          ? const Color(0xFF2377C7)
                          : textPrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: style == 'romanized'
                        ? const Color(0xFF2377C7)
                        : textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OtherLanguageRow extends StatelessWidget {
  const _OtherLanguageRow({
    required this.language,
    required this.selected,
    required this.standaloneMixed,
    required this.textPrimary,
    required this.textSecondary,
    required this.onTap,
  });

  final LanguageCapability language;
  final bool selected;
  final bool standaloneMixed;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final showNative =
        language.nativeName.toLowerCase() != language.englishName.toLowerCase();
    return InkWell(
      key: Key('lang_row_${language.code}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _SelectionCircle(selected: selected),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.englishName,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: textPrimary,
                    ),
                  ),
                  if (showNative || standaloneMixed)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        standaloneMixed
                            ? '${language.nativeName} · Standalone mode'
                            : language.nativeName,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: standaloneMixed
                              ? SvaramTheme.warningOrange
                              : textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!language.supportsNova3MultilingualHint)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: textSecondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Single-lang',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ),
          ],
        ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, height: 1.35, color: color),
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
                            style: TextStyle(fontSize: 12, color: textSecondary),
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
                  'Improves Indian accent & code-switched English words',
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
                  'Keep recognized English words alongside your language in one audio upload.',
                ),
                value: prefs.isAutoMode && prefs.preferredLanguageHints.any((c) => c != 'en')
                    ? prefs.isLanguageSelected('en')
                    : prefs.codeSwitchEnglish,
                onChanged: ctrl.setCodeSwitchEnglish,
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
