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
}

class SnippetsController extends StateNotifier<List<SavedSnippet>> {
  SnippetsController(this._bridge)
      : super(const [
          SavedSnippet(
            id: 'snip-1',
            title: 'Meeting link',
            body: "Let's hop on a quick call here: meet.google.com/kxt-svaram-26",
            category: 'Work',
            pinned: true,
          ),
          SavedSnippet(
            id: 'snip-2',
            title: 'In a meeting reply',
            body: 'In a meeting right now — will call you back in 20 minutes.',
            category: 'Quick replies',
            pinned: true,
          ),
          SavedSnippet(
            id: 'snip-3',
            title: 'Home delivery address',
            body: 'Flat 402, Cedar Heights, 12th Main Indiranagar, Bengaluru 560038',
            category: 'Personal',
            pinned: true,
          ),
          SavedSnippet(
            id: 'snip-4',
            title: 'Email sign-off',
            body: 'Best regards,\nAnanya Krishnan',
            category: 'Work',
            pinned: true,
          ),
        ]) {
    _syncPinned();
  }

  final NativeBridge _bridge;

  void _syncPinned() {
    final payload = state
        .where((s) => s.pinned)
        .map((s) => {'title': s.title, 'body': s.body})
        .toList();
    _bridge.syncSnippets(payload);
  }

  void addSnippet({
    required String title,
    required String body,
    required String category,
  }) {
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
    _syncPinned();
  }

  void togglePin(String id) {
    state = [
      for (final item in state)
        if (item.id == id) item.copyWith(pinned: !item.pinned) else item,
    ];
    _syncPinned();
  }

  void deleteSnippet(String id) {
    state = state.where((s) => s.id != id).toList();
    _syncPinned();
  }
}

final snippetsControllerProvider =
    StateNotifierProvider<SnippetsController, List<SavedSnippet>>((ref) {
  return SnippetsController(ref.watch(nativeBridgeProvider));
});
