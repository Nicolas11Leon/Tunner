import 'dart:io';

import '../../app/headless_composition_root.dart';
import '../../core/logging/domain/i_studio_logger.dart';
import '../../core/logging/infrastructure/studio_stderr_logger.dart';
import '../../features/audio_synthesizer/domain/offline_score_wav_renderer.dart';
import '../../features/dj_console/domain/dj_console_headless_controller.dart';
import '../../features/media_vault/domain/media_vault_headless_controller.dart';
import '../../features/metronome/domain/offline_metronome_track_generator.dart';
import '../../features/mixer/domain/mixer_audio_renderer.dart';
import '../../features/modular_rack/domain/modular_rack_headless_controller.dart';
import '../../features/practice_recorder/domain/offline_practice_take_analyzer.dart';
import '../../features/project_format/data/local_project_storage_repository.dart';
import '../../features/project_format/domain/tunner_project_package.dart';
import '../../features/sheet_music/domain/score_session.dart';
import '../../features/sheet_music/domain/score_tree.dart';
import '../../features/song_library/domain/song_package_entity.dart';
import '../../features/tuner/domain/offline_pitch_contour_analyzer.dart';
import '../security/workspace_path_guard.dart';

/// Callback signature used to forward live UI synchronization events to the
/// optional local IPC bridge (`TunnerIpcBridge`) without coupling MCP modules
/// to socket transport internals.
typedef McpIpcEventCallback =
    void Function(String event, Map<String, dynamic> payload);

/// Unified Pure Dart domain gateway consumed by all Tunner MCP Resources, Tools,
/// and Prompts.
///
/// Wraps [HeadlessCompositionRoot] together with the offline acoustic, DJ,
/// modular rack, media vault, mixer, metronome, and practice-take controllers,
/// while maintaining active session state ([activeScore], [activeProject]) and
/// optional live UI IPC notifications ([onIpcEvent]).
class TunnerHeadlessFacade {
  final HeadlessCompositionRoot root;
  final WorkspacePathGuard pathGuard;
  final LocalProjectStorageRepository projectStorageRepository;
  final DjConsoleHeadlessController djController;
  final ModularRackHeadlessController modularRackController;
  final MediaVaultHeadlessController mediaVaultController;
  final OfflineScoreWavRenderer offlineScoreWavRenderer;
  final OfflinePitchContourAnalyzer offlinePitchContourAnalyzer;
  final OfflineMetronomeTrackGenerator offlineMetronomeTrackGenerator;
  final OfflinePracticeTakeAnalyzer offlinePracticeTakeAnalyzer;
  final MixerAudioRenderer mixerAudioRenderer;

  final DateTime startedAtUtc;
  final ScoreSession scoreSession;
  McpIpcEventCallback? onIpcEvent;

  TunnerProjectPackage? _activeProject;
  bool _isDisposed = false;

  TunnerHeadlessFacade({
    required this.root,
    WorkspacePathGuard? pathGuard,
    LocalProjectStorageRepository? projectStorageRepository,
    DjConsoleHeadlessController? djController,
    ModularRackHeadlessController? modularRackController,
    MediaVaultHeadlessController? mediaVaultController,
    OfflineScoreWavRenderer? offlineScoreWavRenderer,
    OfflinePitchContourAnalyzer? offlinePitchContourAnalyzer,
    OfflineMetronomeTrackGenerator? offlineMetronomeTrackGenerator,
    OfflinePracticeTakeAnalyzer? offlinePracticeTakeAnalyzer,
    MixerAudioRenderer? mixerAudioRenderer,
    ScoreSession? scoreSession,
    this.onIpcEvent,
    bool initializeDefaultRack = false,
  }) : pathGuard =
           pathGuard ??
           WorkspacePathGuard.fromDirectory(root.workspaceDirectory),
       projectStorageRepository =
           projectStorageRepository ??
           LocalProjectStorageRepository(
             baseDirectoryPath:
                 (pathGuard ??
                         WorkspacePathGuard.fromDirectory(
                           root.workspaceDirectory,
                         ))
                     .canonicalRootPath,
           ),
       djController = djController ?? DjConsoleHeadlessController(),
       modularRackController =
           modularRackController ??
           ModularRackHeadlessController(
             initializeDefaultRack: initializeDefaultRack,
           ),
       mediaVaultController =
           mediaVaultController ?? MediaVaultHeadlessController(),
       offlineScoreWavRenderer =
           offlineScoreWavRenderer ?? const OfflineScoreWavRenderer(),
       offlinePitchContourAnalyzer =
           offlinePitchContourAnalyzer ?? const OfflinePitchContourAnalyzer(),
       offlineMetronomeTrackGenerator =
           offlineMetronomeTrackGenerator ??
           const OfflineMetronomeTrackGenerator(),
       offlinePracticeTakeAnalyzer =
           offlinePracticeTakeAnalyzer ?? const OfflinePracticeTakeAnalyzer(),
       mixerAudioRenderer = mixerAudioRenderer ?? const MixerAudioRenderer(),
       scoreSession = scoreSession ?? ScoreSession(),
       startedAtUtc = DateTime.now().toUtc();

  /// Convenience factory that bootstraps [HeadlessCompositionRoot] for
  /// [workspaceDirectory] and assembles all Pure Dart headless controllers.
  factory TunnerHeadlessFacade.create({
    required Directory workspaceDirectory,
    IStudioLogger logger = StudioStderrLogger.instance,
    double initialBpm = 120.0,
    McpIpcEventCallback? onIpcEvent,
    bool initializeDefaultRack = false,
    ScoreSession? scoreSession,
  }) {
    final pathGuard = WorkspacePathGuard.fromDirectory(workspaceDirectory);
    final root = HeadlessCompositionRoot(
      workspaceDirectory: workspaceDirectory,
      logger: logger,
      initialBpm: initialBpm,
    );
    return TunnerHeadlessFacade(
      root: root,
      pathGuard: pathGuard,
      projectStorageRepository: LocalProjectStorageRepository(
        baseDirectoryPath: pathGuard.canonicalRootPath,
      ),
      scoreSession: scoreSession,
      onIpcEvent: onIpcEvent,
      initializeDefaultRack: initializeDefaultRack,
    );
  }

  Directory get workspaceDirectory => root.workspaceDirectory;
  IStudioLogger get logger => root.logger;
  bool get isDisposed => _isDisposed;
  int get uptimeMs =>
      DateTime.now().toUtc().difference(startedAtUtc).inMilliseconds;

  /// Currently loaded score in the headless MCP session, if any.
  HierarchicalScore? get activeScore => scoreSession.activeScore;

  /// Identifier of the currently active score in [scoreSession], if any.
  String? get activeScoreId => scoreSession.activeScoreId;

  /// Composer metadata of the currently active score in [scoreSession].
  String get activeComposer => scoreSession.activeComposer;

  /// Unmodifiable map of all scores currently indexed in [scoreSession].
  Map<String, HierarchicalScore> get sessionScores => scoreSession.scores;

  /// Currently loaded `.tunner` project package in the headless MCP session.
  TunnerProjectPackage? get activeProject => _activeProject;

  /// Updates [activeScore] in [scoreSession] (recording the transition in the
  /// unified undo/redo stack) and optionally emits a `ui.score.updated` IPC event.
  void setActiveScore(
    HierarchicalScore? score, {
    String? scoreId,
    String? composer,
    SongPackage? songPackage,
    bool recordHistory = true,
    String? transitionLabel,
    bool emitEvent = true,
  }) {
    final entry = scoreSession.setActiveScore(
      score,
      scoreId: scoreId,
      composer: composer,
      songPackage: songPackage,
      recordHistory: recordHistory,
      transitionLabel: transitionLabel,
    );
    if (emitEvent) {
      _emitActiveScoreUpdated(entry);
    }
  }

  /// Mutates the currently active score in place (preserving [activeScoreId])
  /// while recording the transition in [scoreSession] undo/redo history.
  void updateActiveScore(
    HierarchicalScore score, {
    String? composer,
    SongPackage? songPackage,
    bool recordHistory = true,
    String? transitionLabel,
    bool emitEvent = true,
  }) {
    final entry = scoreSession.updateActiveScore(
      score,
      composer: composer,
      songPackage: songPackage,
      recordHistory: recordHistory,
      transitionLabel: transitionLabel,
    );
    if (emitEvent) {
      _emitActiveScoreUpdated(entry);
    }
  }

  /// Switches [activeScoreId] to an existing [scoreId] in [scoreSession]
  /// without losing any score state, recording the transition in history.
  bool selectActiveScore(
    String scoreId, {
    bool recordHistory = true,
    String? transitionLabel,
    bool emitEvent = true,
  }) {
    final entry = scoreSession.selectActiveScore(
      scoreId,
      recordHistory: recordHistory,
      transitionLabel: transitionLabel,
    );
    if (entry == null) return false;
    if (emitEvent) {
      _emitActiveScoreUpdated(entry);
    }
    return true;
  }

  /// Reverts the most recent transition or score mutation in [scoreSession].
  bool undoScore({bool emitEvent = true}) {
    final reverted = scoreSession.undo();
    if (reverted == null) return false;
    if (emitEvent) {
      _emitActiveScoreUpdated(scoreSession.activeEntry);
    }
    return true;
  }

  /// Re-applies the most recently undone transition or score mutation in [scoreSession].
  bool redoScore({bool emitEvent = true}) {
    final reapplied = scoreSession.redo();
    if (reapplied == null) return false;
    if (emitEvent) {
      _emitActiveScoreUpdated(scoreSession.activeEntry);
    }
    return true;
  }

  void _emitActiveScoreUpdated(ScoreSessionEntry? entry) {
    final score = entry?.score;
    emitIpcEvent('ui.score.updated', {
      'hasActiveScore': score != null,
      'scoreId': entry?.scoreId,
      'title': score?.title,
      'composer': entry?.composer,
      'measuresCount': score?.measures.length ?? 0,
      if (score != null) 'score': score.toMap(),
    });
  }

  /// Applies a remote `ui.score.updated` payload received from the GUI over IPC
  /// into [scoreSession] without re-emitting an IPC echo event.
  bool applyRemoteScoreUpdate(Map<String, dynamic> payload) {
    final rawScore = payload['score'];
    if (rawScore is! Map) return false;

    final score = HierarchicalScore.fromMap(
      Map<String, dynamic>.from(rawScore),
    );
    final scoreId = payload['scoreId'] as String?;
    final composer = payload['composer'] as String?;

    if (scoreId != null && scoreId == scoreSession.activeScoreId) {
      updateActiveScore(
        score,
        composer: composer,
        transitionLabel: 'GUI live score edit',
        emitEvent: false,
      );
    } else {
      setActiveScore(
        score,
        scoreId: scoreId,
        composer: composer,
        transitionLabel: 'GUI live score update',
        emitEvent: false,
      );
    }
    return true;
  }

  /// Starts real playback on [HeadlessCompositionRoot.scorePlaybackCoordinator]
  /// for the active score (or [scoreId] when specified) and notifies any
  /// connected GUI via `ui.playback.started`.
  ///
  /// Throws [StateError] if no score is available to play (no silent mocks).
  Map<String, dynamic> playActiveScore({
    String? scoreId,
    int startMeasure = 0,
    int startSubTick = 0,
    double? bpm,
  }) {
    if (scoreId != null && scoreId.trim().isNotEmpty) {
      final selected = selectActiveScore(
        scoreId.trim(),
        transitionLabel: 'Select score for playback',
      );
      if (!selected) {
        throw StateError('Score "$scoreId" does not exist in ScoreSession.');
      }
    }

    final score = activeScore;
    if (score == null) {
      throw StateError(
        'No active score in ScoreSession. Create or load a score before calling tunner_play.',
      );
    }

    final coordinator = root.scorePlaybackCoordinator;
    final effectiveBpm = (bpm != null && bpm >= 20.0)
        ? bpm
        : score.baseBpm.toDouble();
    coordinator.bpm = effectiveBpm;
    coordinator.startPlayback(
      score: score,
      startMeasure: startMeasure,
      startSubTick: startSubTick,
    );

    final status = getPlaybackStatus();
    emitIpcEvent('ui.playback.started', {...status, 'score': score.toMap()});
    return status;
  }

  /// Stops (or pauses when [pause] is `true`) real playback on
  /// [HeadlessCompositionRoot.scorePlaybackCoordinator] and emits
  /// `ui.playback.stopped` over IPC.
  Map<String, dynamic> stopPlayback({bool pause = false}) {
    final coordinator = root.scorePlaybackCoordinator;
    if (pause) {
      coordinator.pausePlayback();
    } else {
      coordinator.stopPlayback();
    }

    final status = <String, dynamic>{...getPlaybackStatus(), 'paused': pause};
    emitIpcEvent('ui.playback.stopped', status);
    return status;
  }

  /// Returns a real-time snapshot of [HeadlessCompositionRoot.scorePlaybackCoordinator].
  Map<String, dynamic> getPlaybackStatus() {
    final coordinator = root.scorePlaybackCoordinator;
    final currentScore = coordinator.activeScore ?? activeScore;
    return {
      'isPlaying': coordinator.isPlaying,
      'bpm': coordinator.bpm,
      'measureIndex': coordinator.currentMeasureIndex,
      'subTick': coordinator.currentSubTick,
      'activeScoreId': activeScoreId,
      'activeScoreTitle': currentScore?.title,
      'measuresCount': currentScore?.measures.length ?? 0,
      'ipcAttached': onIpcEvent != null,
    };
  }

  /// Updates [activeProject] and optionally emits a `workspace.project.updated` IPC event.
  void setActiveProject(
    TunnerProjectPackage? project, {
    bool emitEvent = true,
  }) {
    _activeProject = project;
    if (emitEvent) {
      emitIpcEvent('workspace.project.updated', {
        'hasActiveProject': project != null,
        'projectId': project?.projectId,
        'projectName': project?.projectName,
        'masterBpm': project?.masterBpm,
      });
    }
  }

  /// Safely forwards a live synchronization event to [onIpcEvent] when attached.
  void emitIpcEvent(String event, Map<String, dynamic> payload) {
    final callback = onIpcEvent;
    if (callback == null) return;
    try {
      callback(event, payload);
    } catch (e, st) {
      logger.warning(
        'TunnerHeadlessFacade',
        'IPC event callback threw while emitting "$event"',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Builds a deterministic telemetry snapshot for server status and health checks.
  Map<String, dynamic> getServerStatusSnapshot({
    int registeredResources = 0,
    int registeredTools = 0,
    int registeredPrompts = 0,
    List<String> registeredModules = const [],
    bool headlessOnly = true,
    int? ipcPort,
  }) {
    return {
      'status': _isDisposed ? 'disposed' : 'ready',
      'workspacePath': workspaceDirectory.path,
      'headlessOnly': headlessOnly,
      'ipcPort': ipcPort,
      'ipcAttached': onIpcEvent != null,
      'startedAtUtc': startedAtUtc.toIso8601String(),
      'uptimeMs': uptimeMs,
      'hasActiveScore': activeScore != null,
      'activeScoreId': activeScoreId,
      'activeScoreTitle': activeScore?.title,
      'scoreCount': scoreSession.scoreCount,
      'canUndoScore': scoreSession.canUndo,
      'canRedoScore': scoreSession.canRedo,
      'hasActiveProject': _activeProject != null,
      'activeProjectName': _activeProject?.projectName,
      'registeredCounts': {
        'resources': registeredResources,
        'tools': registeredTools,
        'prompts': registeredPrompts,
        'modules': registeredModules.length,
      },
      'registeredModules': registeredModules,
    };
  }

  /// Deterministically disposes the underlying [HeadlessCompositionRoot].
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    root.dispose();
  }
}
