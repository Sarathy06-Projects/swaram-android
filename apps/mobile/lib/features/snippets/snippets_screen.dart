import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../shared/widgets/menu_style.dart';
import '../../shared/widgets/svaram_bottom_nav.dart';
import 'snippets_controller.dart';

class SnippetsScreen extends ConsumerStatefulWidget {
  const SnippetsScreen({super.key});

  @override
  ConsumerState<SnippetsScreen> createState() => _SnippetsScreenState();
}

class _SnippetsScreenState extends ConsumerState<SnippetsScreen> {
  String _selectedCategory = 'All';
  static const _categories = ['All', 'Work', 'Personal', 'Quick replies'];

  @override
  Widget build(BuildContext context) {
    final snippets = ref.watch(snippetsControllerProvider);
    final pinnedCount = snippets.where((s) => s.pinned).length;
    final filtered = _selectedCategory == 'All'
        ? snippets
        : snippets.where((s) => s.category == _selectedCategory).toList();

    void create() => context.push('/notes/new');
    return MenuScaffold(
      tab: SvaramNavTab.notes,
      action: TextButton.icon(
          key: const Key('notes_new_button'),
          onPressed: create,
          style: TextButton.styleFrom(
              backgroundColor: context.ink,
              foregroundColor: context.surface,
              minimumSize: const Size(81, 34),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: menuText(12, FontWeight.w600)),
          icon: const Icon(LucideIcons.plus, size: 16),
          label: const Text('New')),
      body: ListView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          children: [
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                    color: MenuTone.blue.background,
                    borderRadius: BorderRadius.circular(24)),
                child: Row(children: [
                  Icon(LucideIcons.pin,
                      size: 18, color: MenuTone.blue.foreground),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pinnedCount == 1
                              ? '1 pinned snippet active in floating bubble'
                              : '$pinnedCount pinned snippets active in floating bubble',
                          style: menuText(12, FontWeight.w600,
                              color: MenuTone.blue.foreground),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pin a note, then long-press the floating bubble to access it from any app where the bubble appears.',
                          style: menuText(12, FontWeight.w500,
                              color: MenuTone.blue.foreground),
                        ),
                      ],
                    ),
                  ),
                ])),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final category in _categories)
                ChoiceChip(
                    label: Text(category),
                    selected: category == _selectedCategory,
                    labelStyle: menuText(12, FontWeight.w600,
                        color: category == _selectedCategory
                            ? context.surface
                            : context.ink),
                    checkmarkColor: context.surface,
                    showCheckmark: true,
                    shape: const StadiumBorder(),
                    side: BorderSide(
                        color: category == _selectedCategory
                            ? context.ink
                            : context.line),
                    backgroundColor: context.surface,
                    selectedColor: context.ink,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                    onSelected: (_) =>
                        setState(() => _selectedCategory = category)),
            ]),
            const SizedBox(height: 14),
            if (filtered.isEmpty)
              MenuCard(
                  radius: 28,
                  color: MenuTone.purple.background,
                  child: Column(children: [
                    SizedBox(
                        height: 176,
                        child: Center(
                            child: Icon(LucideIcons.notebookPen,
                                color: MenuTone.purple.foreground, size: 72))),
                    Text(
                        snippets.isEmpty
                            ? 'No notes saved yet'
                            : 'No notes in $_selectedCategory',
                        style: menuText(18, FontWeight.w700,
                            color: MenuTone.purple.foreground)),
                    const SizedBox(height: 4),
                    Text(
                        'Save text you want to reuse.',
                        textAlign: TextAlign.center,
                        style: menuText(14, FontWeight.w500,
                            color: MenuTone.purple.foreground)),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                        key: const Key('notes_empty_create_button'),
                        onPressed: create,
                        style: menuButton(context).copyWith(
                            backgroundColor:
                                const WidgetStatePropertyAll(menuInk),
                            foregroundColor:
                                const WidgetStatePropertyAll(Colors.white)),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: const Text('Create note')),
                  ]))
            else
              for (final (i, snippet) in filtered.indexed)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _NoteCard(snippet: snippet, index: i)),
          ]),
    );
  }
}

class _NoteCard extends ConsumerWidget {
  const _NoteCard({required this.snippet, required this.index});
  final SavedSnippet snippet;
  final int index;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = switch (snippet.category) {
      'Quick replies' => MenuTone.gold,
      'Work' => MenuTone.blue,
      _ => index.isEven ? MenuTone.purple : MenuTone.green,
    };
    final controller = ref.read(snippetsControllerProvider.notifier);
    return MenuCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Flexible(
            child: PopupMenuButton<String>(
          tooltip: 'Note options',
          onSelected: (_) => controller.deleteSnippet(snippet.id),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'delete', child: Text('Delete note'))
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.centerLeft,
            child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: tone.background,
                    borderRadius: BorderRadius.circular(16)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                      child: Text(snippet.category,
                          style: menuText(12, FontWeight.w600,
                              color: tone.foreground))),
                  const SizedBox(width: 4),
                  Icon(LucideIcons.chevronDown,
                      size: 12, color: tone.foreground),
                ])),
          ),
        )),
        _NoteButton(
            icon: LucideIcons.pin,
            active: snippet.pinned,
            tooltip: snippet.pinned ? 'Unpin snippet' : 'Pin snippet',
            onTap: () => controller.togglePin(snippet.id)),
        _NoteButton(
            icon: LucideIcons.copy,
            tooltip: 'Copy snippet',
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: snippet.body));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Snippet copied')));
              }
            }),
      ]),
      const SizedBox(height: 6),
      Text(snippet.title,
          style: menuText(16, FontWeight.w600, color: context.ink)),
      const SizedBox(height: 4),
      Text(snippet.body,
          style: menuText(14, FontWeight.w500, color: context.muted)),
    ]));
  }
}

class _NoteButton extends StatelessWidget {
  const _NoteButton(
      {required this.icon,
      required this.tooltip,
      required this.onTap,
      this.active = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      style: IconButton.styleFrom(
          minimumSize: const Size.square(36),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
          backgroundColor: active ? MenuTone.blue.background : context.subtle,
          foregroundColor: active ? menuBlue : context.muted),
      icon: Icon(icon, size: 17));
}
