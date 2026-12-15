import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/providers.dart';
import '../../core/services/native_bridge.dart';

class SavedSnippet {
  const SavedSnippet({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    this.pinned = false,
  });

  final String id;
  final String title;
  final String body;
  final String category;
  final bool pinned;

  SavedSnippet copyWith({
    String? title,
    String? body,
    String? category,
    bool? pinned,
  }) {
    return SavedSnippet(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      category: category ?? this.category,
      pinned: pinned ?? this.pinned,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'category': category,
        'pinned': pinned,
      };

  static SavedSnippet? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim();
    final title = (json['title'] as String?)?.trim();
    final body = (json['body'] as String?)?.trim();
    final category = (json['category'] as String?)?.trim();
    if (title == null || title.isEmpty || body == null || body.isEmpty) {
      return null;
    }
    return SavedSnippet(
      id: (id != null && id.isNotEmpty)
          ? id
          : 'snip-${title.hashCode}-${body.hashCode}',
      title: title,
      body: body,
      category: (category != null && category.isNotEmpty)
          ? category
          : 'Quick replies',
      pinned: json['pinned'] as bool? ?? true,
    );
  }
}

class SnippetsController extends StateNotifier<List<SavedSnippet>> {
  SnippetsController(this._bridge) : super(const []) {
    _hydrateFromNative();
  }

  final NativeBridge _bridge;
  bool _hasLocalMutation = false;

  Future<void> _hydrateFromNative() async {
    final raw = await _bridge.loadAllNotes();
    if (!mounted || _hasLocalMutation) return;
    final loaded = raw
        .map(SavedSnippet.fromJson)
        .whereType<SavedSnippet>()
        .toList(growable: false);
    state = loaded;
    await _syncPinnedOnly();
  }

  Future<void> _persistAndSync() async {
    final notesPayload = state.map((s) => s.toJson()).toList(growable: false);
    await _bridge.saveAllNotes(notesPayload);
    await _syncPinnedOnly();
  }

  Future<void> _syncPinnedOnly() async {
    final payload = state
        .where((s) => s.pinned)
        .map((s) => {'title': s.title, 'body': s.body})
        .toList(growable: false);
    await _bridge.syncSnippets(payload);
  }

  void addSnippet({
    required String title,
    required String body,
    required String category,
  }) {
    _hasLocalMutation = true;
    final id = 'snip-${DateTime.now().millisecondsSinceEpoch}';
    state = [
      SavedSnippet(
        id: id,
        title: title,
        body: body,
        category: category,
        pinned: true,
      ),
      ...state,
    ];
    _persistAndSync();
  }

  void togglePin(String id) {
    _hasLocalMutation = true;
    state = [
      for (final item in state)
        if (item.id == id) item.copyWith(pinned: !item.pinned) else item,
    ];
    _persistAndSync();
  }

  void deleteSnippet(String id) {
    _hasLocalMutation = true;
    state = state.where((s) => s.id != id).toList(growable: false);
    _persistAndSync();
  }
}

final snippetsControllerProvider =
    StateNotifierProvider<SnippetsController, List<SavedSnippet>>((ref) {
  return SnippetsController(ref.watch(nativeBridgeProvider));
});
