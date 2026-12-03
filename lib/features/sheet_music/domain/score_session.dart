import 'package:tunner/core/music_domain/mixer_track_entity.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';

/// Immutable entry managed by [ScoreSession] for a single score indexed by [scoreId].
///
/// Pure Dart: zero dependencies on Flutter UI.
class ScoreSessionEntry {
  final String scoreId;
  final HierarchicalScore score;
  final String composer;
  final SongPackage? songPackage;

  const ScoreSessionEntry({
    required this.scoreId,
    required this.score,
    this.composer = ScoreSession.defaultComposer,
    this.songPackage,
  });

  ScoreSessionEntry copyWith({
    String? scoreId,
    HierarchicalScore? score,
    String? composer,
    SongPackage? songPackage,
  }) {
    return ScoreSessionEntry(
      scoreId: scoreId ?? this.scoreId,
      score: score ?? this.score,
      composer: composer ?? this.composer,
      songPackage: songPackage ?? this.songPackage,
    );
  }

  /// Materializes a [SongPackage] synchronized with [scoreId], [score], and [composer].
  SongPackage toSongPackage() {
    final base = songPackage;
    if (base != null) {
      return base.copyWith(
        id: scoreId,
        title: score.title,
        composer: composer,
        defaultBpm: score.baseBpm,
        score: score,
      );
    }
    return SongPackage(
      id: scoreId,
      title: score.title,
      composer: composer,
      genre: MusicGenre.classical,
      difficulty: SongDifficulty.intermediate,
      defaultBpm: score.baseBpm,
      score: score,
      tracks: const [
        AudioTrack(
          id: 'main_score_track',
          title: 'Main Score',
          instrumentIcon: 'piano',
          volume: 0.9,
        ),
      ],
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ScoreSessionEntry || runtimeType != other.runtimeType) {
      return false;
    }
    return scoreId == other.scoreId &&
        score == other.score &&
        composer == other.composer &&
        songPackage?.id == other.songPackage?.id &&
        songPackage?.title == other.songPackage?.title &&
        songPackage?.composer == other.songPackage?.composer &&
        songPackage?.defaultBpm == other.songPackage?.defaultBpm &&
        songPackage?.score == other.songPackage?.score &&
        (songPackage?.tracks.length ?? 0) ==
            (other.songPackage?.tracks.length ?? 0) &&
        (songPackage?.stemScores.length ?? 0) ==
            (other.songPackage?.stemScores.length ?? 0);
  }

  @override
  int get hashCode => Object.hash(
    scoreId,
    score,
    composer,
    songPackage?.id,
    songPackage?.title,
    songPackage?.composer,
    songPackage?.defaultBpm,
    songPackage?.score,
    songPackage?.tracks.length ?? 0,
    songPackage?.stemScores.length ?? 0,
  );
}

/// Immutable Memento snapshot representing the full multi-score session state.
class ScoreSessionSnapshot {
  final String? activeScoreId;
  final Map<String, ScoreSessionEntry> entries;
  final String? transitionLabel;

  ScoreSessionSnapshot({
    required this.activeScoreId,
    required Map<String, ScoreSessionEntry> entries,
    this.transitionLabel,
  }) : entries = Map<String, ScoreSessionEntry>.unmodifiable(
         Map<String, ScoreSessionEntry>.from(entries),
       );

  ScoreSessionEntry? get activeEntry =>
      activeScoreId == null ? null : entries[activeScoreId];

  HierarchicalScore? get activeScore => activeEntry?.score;

  String get activeComposer =>
      activeEntry?.composer ?? ScoreSession.defaultComposer;
}

/// Central multi-score session manager with a unified deterministic Memento
/// undo/redo history stack across all score transitions and mutations.
///
/// Pure Dart: zero dependencies on Flutter UI.
class ScoreSession {
  static const String defaultComposer = 'Tunner MCP Composer';

  final int maxHistoryLength;
  final Map<String, ScoreSessionEntry> _entries = <String, ScoreSessionEntry>{};
  final List<ScoreSessionSnapshot> _undoStack = <ScoreSessionSnapshot>[];
  final List<ScoreSessionSnapshot> _redoStack = <ScoreSessionSnapshot>[];

  String? _activeScoreId;
  int _nextGeneratedId = 1;

  ScoreSession({this.maxHistoryLength = 100})
    : assert(maxHistoryLength >= 1, 'maxHistoryLength must be >= 1');

  String? get activeScoreId => _activeScoreId;
  ScoreSessionEntry? get activeEntry =>
      _activeScoreId == null ? null : _entries[_activeScoreId];
  HierarchicalScore? get activeScore => activeEntry?.score;
  String get activeComposer => activeEntry?.composer ?? defaultComposer;
  SongPackage? get activeSongPackage => activeEntry?.toSongPackage();

  bool get hasActiveScore => activeScore != null;
  int get scoreCount => _entries.length;
  List<String> get scoreIds => List<String>.unmodifiable(_entries.keys);
  Map<String, ScoreSessionEntry> get entries =>
      Map<String, ScoreSessionEntry>.unmodifiable(_entries);
  Map<String, HierarchicalScore> get scores =>
      Map<String, HierarchicalScore>.unmodifiable({
        for (final entry in _entries.entries) entry.key: entry.value.score,
      });

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get undoCount => _undoStack.length;
  int get redoCount => _redoStack.length;

  bool containsScore(String scoreId) => _entries.containsKey(scoreId);
  HierarchicalScore? getScore(String scoreId) => _entries[scoreId]?.score;
  ScoreSessionEntry? getEntry(String scoreId) => _entries[scoreId];

  /// Generates a deterministic, collision-free score identifier.
  String allocateScoreId({String prefix = 'score'}) {
    final sanitized = prefix.trim().isEmpty ? 'score' : prefix.trim();
    while (true) {
      final candidate = '${sanitized}_${_nextGeneratedId++}';
      if (!_entries.containsKey(candidate)) {
        return candidate;
      }
    }
  }

  /// Captures an immutable snapshot of the current multi-score session state.
  ScoreSessionSnapshot snapshot({String? transitionLabel}) {
    return ScoreSessionSnapshot(
      activeScoreId: _activeScoreId,
      entries: _entries,
      transitionLabel: transitionLabel,
    );
  }

  /// Registers or updates [score] under [scoreId] (or an automatically resolved
  /// identifier), sets it as [activeScoreId], and records the transition in the
  /// unified undo/redo stack.
  ///
  /// Passing `score == null` clears [activeScoreId] while preserving all stored
  /// scores in [_entries] and recording the transition so [undo] can restore it.
  ScoreSessionEntry? setActiveScore(
    HierarchicalScore? score, {
    String? scoreId,
    String? composer,
    SongPackage? songPackage,
    bool recordHistory = true,
    String? transitionLabel,
  }) {
    if (score == null) {
      if (_activeScoreId == null) return null;
      if (recordHistory) {
        _pushUndoSnapshot(
          transitionLabel: transitionLabel ?? 'clearActiveScore',
        );
      }
      _activeScoreId = null;
      return null;
    }

    final resolvedId = _resolveScoreId(
      score: score,
      explicitScoreId: scoreId,
      songPackage: songPackage,
    );
    final existing = _entries[resolvedId];

    final resolvedComposer = (composer != null && composer.trim().isNotEmpty)
        ? composer.trim()
        : (songPackage != null && songPackage.composer.trim().isNotEmpty)
        ? songPackage.composer.trim()
        : (existing?.composer ?? defaultComposer);

    final basePackage = songPackage ?? existing?.songPackage;
    final resolvedPackage = basePackage?.copyWith(
      id: resolvedId,
      title: score.title,
      composer: resolvedComposer,
      defaultBpm: score.baseBpm,
      score: score,
    );

    final newEntry = ScoreSessionEntry(
      scoreId: resolvedId,
      score: score,
      composer: resolvedComposer,
      songPackage: resolvedPackage,
    );

    if (_activeScoreId == resolvedId && existing == newEntry) {
      return existing;
    }

    if (recordHistory) {
      _pushUndoSnapshot(transitionLabel: transitionLabel ?? 'setActiveScore');
    }

    _entries[resolvedId] = newEntry;
    _activeScoreId = resolvedId;
    return newEntry;
  }

  /// Switches [activeScoreId] to an existing [scoreId] without losing any
  /// registered score state and records the transition in the undo/redo stack.
  ///
  /// Returns `null` if [scoreId] is not registered in the session.
  ScoreSessionEntry? selectActiveScore(
    String scoreId, {
    bool recordHistory = true,
    String? transitionLabel,
  }) {
    final trimmed = scoreId.trim();
    if (trimmed.isEmpty) return null;
    final existing = _entries[trimmed];
    if (existing == null) return null;
    if (_activeScoreId == trimmed) return existing;

    if (recordHistory) {
      _pushUndoSnapshot(
        transitionLabel: transitionLabel ?? 'selectActiveScore',
      );
    }
    _activeScoreId = trimmed;
    return existing;
  }

  /// Mutates the currently active score in place (preserving [activeScoreId]
  /// even if title or metadata change) and records the transition in history.
  ScoreSessionEntry? updateActiveScore(
    HierarchicalScore score, {
    String? composer,
    SongPackage? songPackage,
    bool recordHistory = true,
    String? transitionLabel,
  }) {
    return setActiveScore(
      score,
      scoreId: _activeScoreId,
      composer: composer,
      songPackage: songPackage,
      recordHistory: recordHistory,
      transitionLabel: transitionLabel ?? 'updateActiveScore',
    );
  }

  /// Reverts the most recent session transition or score mutation.
  ScoreSessionSnapshot? undo() {
    if (_undoStack.isEmpty) return null;
    _redoStack.add(snapshot(transitionLabel: 'redo'));
    final previous = _undoStack.removeLast();
    _restoreSnapshot(previous);
    return snapshot(transitionLabel: previous.transitionLabel);
  }

  /// Re-applies the most recently undone session transition or score mutation.
  ScoreSessionSnapshot? redo() {
    if (_redoStack.isEmpty) return null;
    _undoStack.add(snapshot(transitionLabel: 'undo'));
    final next = _redoStack.removeLast();
    _restoreSnapshot(next);
    return snapshot(transitionLabel: next.transitionLabel);
  }

  /// Clears all scores and history stacks (optionally recording a snapshot).
  void clear({bool recordHistory = false}) {
    if (recordHistory && (_entries.isNotEmpty || _activeScoreId != null)) {
      _pushUndoSnapshot(transitionLabel: 'clear');
    } else if (!recordHistory) {
      _undoStack.clear();
      _redoStack.clear();
    }
    _entries.clear();
    _activeScoreId = null;
  }

  String _resolveScoreId({
    required HierarchicalScore score,
    String? explicitScoreId,
    SongPackage? songPackage,
  }) {
    if (explicitScoreId != null && explicitScoreId.trim().isNotEmpty) {
      return explicitScoreId.trim();
    }
    if (songPackage != null && songPackage.id.trim().isNotEmpty) {
      return songPackage.id.trim();
    }
    final currentId = _activeScoreId;
    if (currentId != null && _entries[currentId]?.score.title == score.title) {
      return currentId;
    }
    return allocateScoreId();
  }

  void _pushUndoSnapshot({String? transitionLabel}) {
    _undoStack.add(snapshot(transitionLabel: transitionLabel));
    if (_undoStack.length > maxHistoryLength) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _restoreSnapshot(ScoreSessionSnapshot target) {
    _entries
      ..clear()
      ..addAll(target.entries);
    _activeScoreId = target.activeScoreId;
  }
}
