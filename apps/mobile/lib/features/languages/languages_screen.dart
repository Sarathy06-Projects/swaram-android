import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/languages.dart';
import '../../core/theme/svaram_theme.dart';
import 'languages_controller.dart';

class LanguagesScreen extends ConsumerStatefulWidget {
  const LanguagesScreen({super.key});

  @override
  ConsumerState<LanguagesScreen> createState() => _LanguagesScreenState();
}

class _LanguagesScreenState extends ConsumerState<LanguagesScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(languagePreferencesProvider);
    final controller = ref.read(languagePreferencesProvider.notifier);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? SvaramTheme.darkSurface : Colors.white;
    final borderColor =
        isDark ? SvaramTheme.darkBorder : SvaramTheme.borderNeutral;
    final textSecondary =
        isDark ? SvaramTheme.darkTextSecondary : SvaramTheme.textSecondary;

    final query = _search.trim().toLowerCase();
    final specificLanguages = kSupportedLanguages
        .where((l) => l.code != 'multi')
        .where((l) =>
            query.isEmpty ||
            l.name.toLowerCase().contains(query) ||
            l.nativeName.toLowerCase().contains(query))
        .toList();

    final recentLanguages = kSupportedLanguages
        .where((l) => prefs.recentlyUsed.contains(l.code))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Languages')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Search languages...',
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
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text(
                    'Multilingual mode',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Speak naturally in supported languages, including mixed-language speech.',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                  value: prefs.preferredLanguage == 'multi',
                  activeThumbColor: SvaramTheme.primaryPurple,
                  onChanged: (enabled) =>
                      controller.setLanguage(enabled ? 'multi' : 'en-IN'),
                ),
                Divider(height: 1, color: borderColor),
                SwitchListTile(
                  title: const Text('Auto punctuation'),
                  value: prefs.autoPunctuation,
                  activeThumbColor: SvaramTheme.primaryPurple,
                  onChanged: controller.setAutoPunctuation,
                ),
              ],
            ),
          ),
          if (recentLanguages.isNotEmpty && query.isEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'RECENTLY USED',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: RadioGroup<String>(
                groupValue: prefs.preferredLanguage,
                onChanged: (value) {
                  if (value != null) controller.setLanguage(value);
                },
                child: Column(
                  children: recentLanguages.map((lang) {
                    return RadioListTile<String>(
                      title: Text(lang.name),
                      subtitle: Text(lang.nativeName),
                      value: lang.code,
                      activeColor: SvaramTheme.primaryPurple,
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'PREFERRED LANGUAGE',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: RadioGroup<String>(
              groupValue: prefs.preferredLanguage,
              onChanged: (value) {
                if (value != null) controller.setLanguage(value);
              },
              child: Column(
                children: specificLanguages.map((lang) {
                  return RadioListTile<String>(
                    title: Text(lang.name),
                    subtitle: Text(lang.nativeName),
                    value: lang.code,
                    activeColor: SvaramTheme.primaryPurple,
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
