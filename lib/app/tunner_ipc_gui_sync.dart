import 'dart:async';

import 'package:tunner_mcp/tunner_mcp.dart';

import '../features/sheet_music/domain/score_playback_coordinator.dart';
import '../features/sheet_music/domain/score_session.dart';
import 'package:tunner/core/music_domain/score_tree.dart';

/// Bidirectional IPC synchronization coordinator linking a server-mode
/// [TunnerIpcBridge] with the GUI's [ScoreSession] and [ScorePlaybackCoordinator].
///
/// Suppresses echo loops when applying remote MCP agent events to the GUI
/// and broadcasts local GUI score edits/playback transitions back to connected
/// authenticated MCP clients.
class TunnerIpcGuiSync {
  final TunnerIpcBridge bridge;
  final ScoreSession scoreSession;
  final ScorePlaybackCoordinator playbackCoordinator;

  void Function(HierarchicalScore score, {String? scoreId, String? composer})?
  onRemoteScoreUpdated;
  void Function(
    HierarchicalScore score, {
    int startMeasure,
    int startSubTick,
    double? bpm,
  })?
  onRemotePlaybackStart;
  void Function({bool pause})? onRemotePlaybackStop;

  StreamSubscription<TunnerIpcEvent>? _subscription;
  bool _isApplyingRemoteEvent = false;
  bool _isDisposed = false;

  TunnerIpcGuiSync({
    required this.bridge,
    required this.scoreSession,
    required this.playbackCoordinator,
    this.onRemoteScoreUpdated,
    this.onRemotePlaybackStart,
    this.onRemotePlaybackStop,
  }) {
    _subscription = bridge.events.listen(_handleIncomingEvent);
  }

  bool get isApplyingRemoteEvent => _isApplyingRemoteEvent;
  bool get isDisposed => _isDisposed;

  void _runWithoutEcho(void Function() action) {
    final prev = _isApplyingRemoteEvent;
    _isApplyingRemoteEvent = true;
    try {
      action();
    } finally {
      _isApplyingRemoteEvent = prev;
    }
  }

  void _handleIncomingEvent(TunnerIpcEvent event) {
    if (_isDisposed) return;

    switch (event.event) {
      case 'ui.score.updated':
        _handleRemoteScoreUpdated(event.payload);
        break;
      case 'ui.playback.started':
        _handleRemotePlaybackStarted(event.payload);
        break;
      case 'ui.playback.stopped':
        _handleRemotePlaybackStopped(event.payload);
        break;
      default:
        break;
    }
  }

  void _handleRemoteScoreUpdated(Map<String, dynamic> payload) {
    if (payload['source'] == 'gui') return;

    final rawScore = payload['score'];
    if (rawScore is! Map) return;

    final score = HierarchicalScore.fromMap(
      Map<String, dynamic>.from(rawScore),
    );
    final scoreId = payload['scoreId'] as String?;
    final composer = payload['composer'] as String?;

    _runWithoutEcho(() {
      if (scoreId != null && scoreId == scoreSession.activeScoreId) {
        scoreSession.updateActiveScore(
          score,
          composer: composer,
          transitionLabel: 'IPC remote score update',
        );
      } else {
        scoreSession.setActiveScore(
          score,
          scoreId: scoreId,
          composer: composer,
          transitionLabel: 'IPC remote score set',
        );
      }

      final callback = onRemoteScoreUpdated;
      if (callback != null) {
        callback(
          score,
          scoreId: scoreSession.activeScoreId,
          composer: scoreSession.activeComposer,
        );
      }
    });
  }

  void _handleRemotePlaybackStarted(Map<String, dynamic> payload) {
    if (payload['source'] == 'gui') return;

    HierarchicalScore? score;
    final rawScore = payload['score'];
    if (rawScore is Map) {
      score = HierarchicalScore.fromMap(Map<String, dynamic>.from(rawScore));
    }
    score ??= scoreSession.activeScore ?? playbackCoordinator.activeScore;
    if (score == null) return;

    final startMeasure = (payload['measureIndex'] as num?)?.toInt() ?? 0;
    final startSubTick = (payload['subTick'] as num?)?.toInt() ?? 0;
    final bpm = (payload['bpm'] as num?)?.toDouble();

    _runWithoutEcho(() {
      if (bpm != null && bpm >= 20.0) {
        playbackCoordinator.bpm = bpm;
      }
      final callback = onRemotePlaybackStart;
      if (callback != null) {
        callback(
          score!,
          startMeasure: startMeasure,
          startSubTick: startSubTick,
          bpm: bpm,
        );
      } else {
        playbackCoordinator.startPlayback(
          score: score!,
          startMeasure: startMeasure,
          startSubTick: startSubTick,
        );
      }
    });
  }

  void _handleRemotePlaybackStopped(Map<String, dynamic> payload) {
    if (payload['source'] == 'gui') return;
    final pause = payload['pause'] == true || payload['paused'] == true;

    _runWithoutEcho(() {
      final callback = onRemotePlaybackStop;
      if (callback != null) {
        callback(pause: pause);
      } else if (pause) {
        playbackCoordinator.pausePlayback();
      } else {
        playbackCoordinator.stopPlayback();
      }
    });
  }

  /// Records a local GUI score mutation in [scoreSession] and broadcasts it
  /// to connected authenticated MCP clients unless currently applying a remote event.
  void emitGuiScoreUpdated(
    HierarchicalScore score, {
    String? scoreId,
    String? composer,
  }) {
    if (_isDisposed || _isApplyingRemoteEvent) return;

    final entry = (scoreId != null && scoreId == scoreSession.activeScoreId)
        ? scoreSession.updateActiveScore(
            score,
            composer: composer,
            transitionLabel: 'GUI score edit',
          )
        : scoreSession.setActiveScore(
            score,
            scoreId: scoreId ?? scoreSession.activeScoreId,
            composer: composer,
            transitionLabel: 'GUI score edit',
          );

    bridge.broadcastEvent('ui.score.updated', {
      'source': 'gui',
      'hasActiveScore': true,
      'scoreId': entry?.scoreId ?? scoreSession.activeScoreId,
      'title': score.title,
      'composer': entry?.composer ?? scoreSession.activeComposer,
      'measuresCount': score.measures.length,
      'score': score.toMap(),
    });
  }

  /// Broadcasts a local GUI playback transition to connected MCP clients.
  void emitGuiPlaybackState({required bool isPlaying, bool paused = false}) {
    if (_isDisposed || _isApplyingRemoteEvent) return;
    bridge.broadcastEvent(
      isPlaying ? 'ui.playback.started' : 'ui.playback.stopped',
      {
        'source': 'gui',
        'isPlaying': isPlaying,
        'paused': paused,
        'scoreId': scoreSession.activeScoreId,
        'bpm': playbackCoordinator.bpm,
        'measureIndex': playbackCoordinator.currentMeasureIndex,
        'subTick': playbackCoordinator.currentSubTick,
      },
    );
  }

  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _subscription?.cancel();
    _subscription = null;
  }
}
