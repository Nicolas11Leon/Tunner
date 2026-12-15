import 'dj_deck_entity.dart';

enum DjTrackHistoryFormat { txt, m3u }

class DjTrackHistoryEntry {
  final String deckId;
  final String title;
  final String artist;
  final String? audioPath;
  final DateTime startedAt;

  const DjTrackHistoryEntry({
    required this.deckId,
    required this.title,
    required this.artist,
    required this.audioPath,
    required this.startedAt,
  });
}

/// Session history of track starts; playback callbacks never perform file I/O.
class DjTrackHistory {
  static const maxEntries = 1000;
  final DateTime Function() clock;
  final List<DjTrackHistoryEntry> _entries = [];
  final Set<String> _startedDecks = {};

  DjTrackHistory({DateTime Function()? clock}) : clock = clock ?? DateTime.now;

  List<DjTrackHistoryEntry> get entries => List.unmodifiable(_entries);

  void trackLoaded(String deckId) => _startedDecks.remove(deckId);

  void started(DjDeckEntity deck) {
    if (!_startedDecks.add(deck.deckId)) return;
    _entries.add(
      DjTrackHistoryEntry(
        deckId: deck.deckId,
        title: deck.trackTitle,
        artist: deck.artist,
        audioPath: deck.audioPath,
        startedAt: clock(),
      ),
    );
    if (_entries.length > maxEntries) _entries.removeAt(0);
  }

  static String _line(String value) =>
      value.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  String export(DjTrackHistoryFormat format) {
    if (format == DjTrackHistoryFormat.txt) {
      return _entries
              .map(
                (entry) =>
                    '${entry.startedAt.toIso8601String()} | ${entry.deckId} | ${_line(entry.artist)} - ${_line(entry.title)}',
              )
              .join('\n') +
          (_entries.isEmpty ? '' : '\n');
    }
    final lines = <String>['#EXTM3U'];
    for (final entry in _entries) {
      final path = entry.audioPath?.trim();
      if (path == null || path.isEmpty || path.contains(RegExp(r'[\r\n]'))) {
        continue;
      }
      lines.add('#EXTINF:-1,${_line(entry.artist)} - ${_line(entry.title)}');
      lines.add(path.startsWith('#') ? './$path' : path);
    }
    return '${lines.join('\n')}\n';
  }

  bool get hasPlayablePaths => _entries.any((entry) {
    final path = entry.audioPath?.trim();
    return path != null && path.isNotEmpty && !path.contains(RegExp(r'[\r\n]'));
  });
}
