/// Collects one Deepgram streaming session. Speech boundaries never stop capture.
class TranscriptAccumulator {
  TranscriptAccumulator(this.sessionId);

  final String sessionId;
  final Map<double, _Segment> _segments = {};
  String interim = '';

  String get finalized {
    final ordered = _segments.keys.toList()..sort();
    return ordered.map((start) => _segments[start]!.text).join(' ');
  }

  List<Map<String, dynamic>> get words {
    final ordered = _segments.keys.toList()..sort();
    return List.unmodifiable(ordered.expand((s) => _segments[s]!.words));
  }

  Set<String> get detectedLanguages => {
        for (final word in words)
          if (word['language'] is String) word['language'] as String,
      };

  void accept(String session, Map<String, dynamic> event) {
    if (session != sessionId || event['type'] != 'Results') return;
    final channel = event['channel'];
    if (channel is! Map) return;
    final alternatives = channel['alternatives'];
    if (alternatives is! List || alternatives.isEmpty) return;
    final best = alternatives.first;
    if (best is! Map || best['transcript'] is! String) return;
    final text = (best['transcript'] as String).trim();
    if (event['is_final'] != true) {
      interim = text;
      return;
    }
    final start = event['start'];
    final duration = event['duration'];
    if (start is! num ||
        duration is! num ||
        !start.isFinite ||
        !duration.isFinite ||
        start < 0 ||
        duration < 0) return;
    interim = '';
    if (text.isEmpty) return;
    final timestamp = start.toDouble();
    final end = timestamp + duration.toDouble();
    // Ignore duplicate ranges without discarding genuine repeated words.
    if (_segments.values.any((s) => timestamp >= s.start && end <= s.end))
      return;
    _segments.removeWhere((_, s) => s.start >= timestamp && s.end <= end);
    final metadata = best['words'];
    _segments[timestamp] = _Segment(
        timestamp,
        end,
        text,
        metadata is List
            ? metadata
                .whereType<Map>()
                .map((w) => Map<String, dynamic>.from(w))
                .toList()
            : []);
  }
}

class _Segment {
  const _Segment(this.start, this.end, this.text, this.words);
  final double start;
  final double end;
  final String text;
  final List<Map<String, dynamic>> words;
}
