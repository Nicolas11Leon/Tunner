import 'dart:typed_data';

import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import '../../../../core/audio/domain/audio_device_matrix_entity.dart';
import '../../../../core/packaging/domain/tunner_project_package_entity.dart';
import '../../../audio_synthesizer/domain/polyphonic/polyphonic_synth_voice.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable de la sincronización remota de partituras
/// por IPC y el empaquetado/desempaquetado canónico `.tunner`.
class TunerProjectSyncController {
  final TunerVmContext _ctx;

  TunerProjectSyncController(this._ctx);

  void applyRemoteScore(
    HierarchicalScore score, {
    String? scoreId,
    String? composer,
  }) {
    final prev = _ctx.isApplyingRemoteScoreSync;
    _ctx.isApplyingRemoteScoreSync = true;
    try {
      final resolvedId = (scoreId != null && scoreId.isNotEmpty)
          ? scoreId
          : _ctx.activePackage.id;
      final resolvedComposer = (composer != null && composer.isNotEmpty)
          ? composer
          : _ctx.activePackage.composer;
      final existingIdx = _ctx.workspaceScores.indexWhere(
        (s) => s.id == resolvedId,
      );
      final basePkg = existingIdx >= 0
          ? _ctx.workspaceScores[existingIdx]
          : _ctx.activePackage;
      final updatedPkg = basePkg.copyWith(
        id: resolvedId,
        title: score.title,
        composer: resolvedComposer,
        defaultBpm: score.baseBpm,
        score: score,
      );

      final isNewScore = _ctx.activePackage.id != updatedPkg.id;
      _ctx.activePackage = updatedPkg;
      _ctx.bpm = score.baseBpm;
      _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();

      if (existingIdx >= 0) {
        _ctx.workspaceScores[existingIdx] = updatedPkg;
      } else {
        _ctx.workspaceScores.insert(0, updatedPkg);
      }

      if (isNewScore) {
        _ctx.isCountingIn = false;
        _ctx.countInBeat = 0;
        _ctx.currentSubTick = -1;
        _ctx.currentMeasureIndex = 0;
        _ctx.measureHistory.clear();
        _ctx.lastEvaluatedNote = null;
        _ctx.activeEvaluations.clear();
      }
      _ctx.notifyListeners();
    } finally {
      _ctx.isApplyingRemoteScoreSync = prev;
    }
  }

  void startSyncedScorePlayback({
    HierarchicalScore? score,
    int startMeasure = 0,
    int startSubTick = 0,
    double? bpm,
  }) {
    final prev = _ctx.isApplyingRemoteScoreSync;
    _ctx.isApplyingRemoteScoreSync = true;
    try {
      if (score != null) {
        applyRemoteScore(score);
      }
      if (bpm != null && bpm >= 20.0) {
        _ctx.bpm = bpm.round();
        _ctx.scorePlaybackCoordinator.bpm = bpm;
      } else {
        _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();
      }
      _ctx.scorePlaybackCoordinator.startPlayback(
        score: _ctx.activePackage.score,
        startMeasure: startMeasure,
        startSubTick: startSubTick,
      );
      _ctx.notifyListeners();
    } finally {
      _ctx.isApplyingRemoteScoreSync = prev;
    }
  }

  void stopSyncedScorePlayback({bool pause = false}) {
    final prev = _ctx.isApplyingRemoteScoreSync;
    _ctx.isApplyingRemoteScoreSync = true;
    try {
      if (pause) {
        _ctx.scorePlaybackCoordinator.pausePlayback();
      } else {
        _ctx.scorePlaybackCoordinator.stopPlayback();
      }
      _ctx.notifyListeners();
    } finally {
      _ctx.isApplyingRemoteScoreSync = prev;
    }
  }

  Uint8List exportCurrentProjectToTunner({
    String? projectTitle,
    String? author,
  }) {
    final pkg = TunerVmContext.packageTransfer.buildProjectPackage(
      projectTitle: projectTitle,
      author: author,
      activePackage: _ctx.activePackage,
      bpm: _ctx.bpm,
      synthVoicePool: _ctx.polyphonicVoicePool,
      routingMatrix: _ctx.audioDeviceMatrixService?.matrix,
    );
    return _ctx.packageCodec.encodePackage(pkg);
  }

  TunnerProjectPackageEntity importProjectFromTunnerBytes(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) {
    final pkg = TunerVmContext.packageTransfer.decodePackage(
      _ctx.packageCodec,
      bytes,
      verifyHashes: verifyHashes,
    );
    _applyImportedTunnerPackage(pkg);
    return pkg;
  }

  Future<TunnerProjectPackageEntity> importProjectFromTunnerBytesAsync(
    Uint8List bytes, {
    bool verifyHashes = true,
  }) async {
    final pkg = await _ctx.packageCodec.decodePackageAsync(
      bytes,
      verifyHashes: verifyHashes,
    );
    _applyImportedTunnerPackage(pkg);
    return pkg;
  }

  void _applyImportedTunnerPackage(TunnerProjectPackageEntity pkg) {
    if (pkg.manifest.bpm > 0) {
      _ctx.bpm = pkg.manifest.bpm.round().clamp(20, 300);
      _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();
    }

    if (pkg.synthPresetJson != null) {
      final waveStr = pkg.synthPresetJson!['waveform'] as String?;
      if (waveStr != null) {
        for (final w in SynthWaveform.values) {
          if (w.name == waveStr) {
            _ctx.polyphonicVoicePool.waveform = w;
            break;
          }
        }
      }
      final attack = (pkg.synthPresetJson!['attack'] as num?)?.toDouble();
      if (attack != null) _ctx.polyphonicVoicePool.attackSeconds = attack;
      final decay = (pkg.synthPresetJson!['decay'] as num?)?.toDouble();
      if (decay != null) _ctx.polyphonicVoicePool.decaySeconds = decay;
      final sustain = (pkg.synthPresetJson!['sustain'] as num?)?.toDouble();
      if (sustain != null) _ctx.polyphonicVoicePool.sustainLevel = sustain;
      final release = (pkg.synthPresetJson!['release'] as num?)?.toDouble();
      if (release != null) _ctx.polyphonicVoicePool.releaseSeconds = release;
      final pw = (pkg.synthPresetJson!['pulseWidth'] as num?)?.toDouble();
      if (pw != null) _ctx.polyphonicVoicePool.pulseWidth = pw;
      final gain = (pkg.synthPresetJson!['masterGain'] as num?)?.toDouble();
      if (gain != null) _ctx.polyphonicVoicePool.masterGain = gain;
    }

    if (pkg.routingMatrixJson != null &&
        _ctx.audioDeviceMatrixService != null) {
      final restoredMatrix = AudioDeviceMatrixEntity.fromJson(
        pkg.routingMatrixJson!,
      );
      _ctx.audioDeviceMatrixService!.restoreMatrix(restoredMatrix);
    }

    if (pkg.scoreJson != null &&
        pkg.scoreJson!['songPackage'] is Map<String, dynamic>) {
      try {
        final pkgMap = pkg.scoreJson!['songPackage'] as Map<String, dynamic>;
        _ctx.activePackage = SongPackage.fromMap(pkgMap);
      } catch (e) {
        _ctx.logger.warning(
          'TunerViewModel',
          'Error deserializando songPackage en proyecto: $e',
        );
      }
    }

    _ctx.notifyListeners();
  }
}
