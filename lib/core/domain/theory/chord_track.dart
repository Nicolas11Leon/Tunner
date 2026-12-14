import 'chord_symbol.dart';

class ChordTrack {
  final Map<int, ChordSymbol> entries; // measureNumber -> ChordSymbol

  ChordTrack({required Map<int, ChordSymbol> entries})
    : entries = Map.unmodifiable(entries);

  Map<String, dynamic> toJson() => {
    'entries': entries.map((k, v) => MapEntry(k.toString(), v.rawSymbol)),
  };

  factory ChordTrack.fromJson(Map<String, dynamic> json) {
    final entriesMap = <int, ChordSymbol>{};
    final rawEntries = json['entries'] as Map<String, dynamic>? ?? {};
    rawEntries.forEach((k, v) {
      final measureNum = int.tryParse(k) ?? 1;
      final chordStr = v.toString();
      try {
        entriesMap[measureNum] = ChordSymbol.parse(chordStr);
      } catch (_) {
        // Fallback or ignore invalid chord
      }
    });

    return ChordTrack(entries: entriesMap);
  }
}
