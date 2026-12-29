import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../../core/audio/domain/canonical_wav_codec.dart';
import '../../domain/dj_action.dart';
import '../../domain/dj_track_history.dart';
import '../../domain/dj_channel_fx_entity.dart';
import '../../domain/dj_crossfader_entity.dart';
import '../../domain/dj_session_cue_sheet.dart';
import 'dj_vm_context.dart';

class DjVmMixerFxController {
  final DjVmContext ctx;

  const DjVmMixerFxController(this.ctx);

  void setCrossfaderPosition(double position) {
    final wasMixing = ctx.automix.isActive;
    ctx.orchestrator.setCrossfaderPosition(position);
    ctx.syncAudioVolumes();
    // Mover el crossfader a mano cancela la mezcla automática.
    if (wasMixing) ctx.syncAutomixDecks();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setCrossfaderCurve(CrossfaderCurve curve) {
    ctx.orchestrator.setCrossfaderCurve(curve);
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setMasterVolume(double volume) {
    ctx.orchestrator.setMasterVolume(volume);
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void togglePlay(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    ctx.orchestrator.togglePlay(id);
    final isPlaying = id == 'A' ? ctx.deckA.isPlaying : ctx.deckB.isPlaying;
    if (isPlaying) {
      unawaited(ctx.deckAudioPlayer.playDeck(id));
    } else {
      unawaited(ctx.deckAudioPlayer.pauseDeck(id));
    }
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Inicia reproducción explícitamente en [deckId] sin alternar si ya está sonando.
  void playDeck(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    final isPlaying = id == 'A' ? ctx.deckA.isPlaying : ctx.deckB.isPlaying;
    if (!isPlaying) {
      togglePlay(id);
    }
  }

  /// Pausa explícitamente [deckId] sin iniciarlo si ya estaba detenido.
  void pauseDeck(String deckId) {
    final id = ctx.normalizeDeckId(deckId);
    final isPlaying = id == 'A' ? ctx.deckA.isPlaying : ctx.deckB.isPlaying;
    if (isPlaying) {
      togglePlay(id);
    }
  }

  /// Detiene la reproducción en todos los platos activos (Deck A y Deck B).
  void stopAll() {
    if (ctx.deckA.isPlaying) togglePlay('A');
    if (ctx.deckB.isPlaying) togglePlay('B');
  }

  void triggerCue(String deckId) {
    ctx.triggerMomentaryPulse(
      deckId == 'A' ? DjAction.deckACue : DjAction.deckBCue,
    );
    ctx.orchestrator.triggerCue(deckId);
    final deck = deckId == 'A' ? ctx.deckA : ctx.deckB;
    unawaited(
      ctx.deckAudioPlayer.seekDeck(
        deckId,
        Duration(milliseconds: deck.cuePositionMs),
      ),
    );
    if (deck.isPlaying) {
      unawaited(ctx.deckAudioPlayer.playDeck(deckId));
    } else {
      unawaited(ctx.deckAudioPlayer.pauseDeck(deckId));
    }
    ctx.syncAudioVolumes();
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void syncBpm(String deckId) {
    ctx.orchestrator.syncBpm(deckId);
    ctx.syncDeckPlaybackRate(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void adjustPitch(String deckId, double delta) {
    ctx.orchestrator.adjustPitch(deckId, delta);
    ctx.syncDeckPlaybackRate(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void resetPitch(String deckId) {
    ctx.orchestrator.resetPitch(deckId);
    ctx.syncDeckPlaybackRate(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  /// Sincroniza la velocidad de reproducción y BPM del deck con el tempo objetivo del reloj maestro.
  void syncDeckToBpm(String deckId, double targetBpm) {
    final id = ctx.normalizeDeckId(deckId);
    final deck = id == 'A' ? ctx.deckA : ctx.deckB;
    if (deck.bpm <= 0) return;
    final multiplier = (targetBpm / deck.bpm).clamp(0.5, 2.0);
    ctx.orchestrator.setPitchMultiplier(id, multiplier);
    ctx.syncDeckPlaybackRate(id);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void triggerHotCue(String deckId, int index) {
    final actions = deckId == 'A'
        ? DjHotCueActions.deckA
        : DjHotCueActions.deckB;
    if (index >= 1 && index <= actions.length) {
      ctx.triggerMomentaryPulse(actions[index - 1]);
    }
    final deckBefore = deckId == 'A' ? ctx.deckA : ctx.deckB;
    final hadExistingCue = deckBefore.hotCues.containsKey(index);
    ctx.orchestrator.triggerHotCue(deckId, index);
    final deckAfter = deckId == 'A' ? ctx.deckA : ctx.deckB;
    if (hadExistingCue) {
      unawaited(
        ctx.deckAudioPlayer.seekDeck(
          deckId,
          Duration(milliseconds: deckAfter.currentPositionMs),
        ),
      );
      unawaited(ctx.deckAudioPlayer.playDeck(deckId));
    }
    if (!hadExistingCue) ctx.persistHotCues?.call(deckId, index);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void clearHotCue(String deckId, int index) {
    ctx.orchestrator.clearHotCue(deckId, index);
    ctx.persistHotCues?.call(deckId, index);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleEqKill(String deckId, String band) {
    ctx.orchestrator.toggleEqKill(deckId, band);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setEqGains(String deckId, {double? low, double? mid, double? high}) {
    ctx.orchestrator.setEqGains(deckId, low: low, mid: mid, high: high);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setEqBypass(String deckId, bool bypassed) {
    ctx.orchestrator.setEqBypass(deckId, bypassed);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setChannelFilter(String deckId, double position) {
    ctx.orchestrator.setChannelFilter(deckId, position);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setFilterBypass(String deckId, bool bypassed) {
    ctx.orchestrator.setFilterBypass(deckId, bypassed);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleChannelDelay(String deckId) {
    ctx.orchestrator.toggleChannelDelay(deckId);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setChannelDelayDivision(String deckId, DjDelayDivision division) {
    ctx.orchestrator.setChannelDelayDivision(deckId, division);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setChannelDelayParams(
    String deckId, {
    double? feedback,
    double? dryWet,
  }) {
    ctx.orchestrator.setChannelDelayParams(
      deckId,
      feedback: feedback,
      dryWet: dryWet,
    );
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void toggleBeatFx(String deckId) {
    ctx.orchestrator.toggleBeatFx(deckId);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setBeatFxType(String deckId, DjBeatFxType type) {
    ctx.orchestrator.setBeatFxType(deckId, type);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setBeatFxDivision(String deckId, DjBeatFxDivision division) {
    ctx.orchestrator.setBeatFxDivision(deckId, division);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setBeatFxParams(String deckId, {double? dryWet, double? param}) {
    ctx.orchestrator.setBeatFxParams(deckId, dryWet: dryWet, param: param);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void setDeckReverbSend(String deckId, double sendLevel) {
    ctx.orchestrator.setDeckReverbSend(deckId, sendLevel);
    ctx.syncDeckEffects(deckId);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void startRecording({DjSessionRecordingFormat? format}) {
    ctx.lastRecordedWavBytes = null;
    ctx.lastRecordedCueSheet = null;
    ctx.lastRecordedAudioFileName = null;
    ctx.orchestrator.startRecording(
      DateTime.now().millisecondsSinceEpoch,
      format: format,
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void pauseRecording() {
    ctx.orchestrator.pauseRecording(DateTime.now().millisecondsSinceEpoch);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void resumeRecording() {
    ctx.orchestrator.resumeRecording(DateTime.now().millisecondsSinceEpoch);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void togglePauseRecording() {
    if (ctx.recorder.isPaused) {
      resumeRecording();
    } else {
      pauseRecording();
    }
  }

  void setRecordingFormat(DjSessionRecordingFormat format) {
    ctx.orchestrator.setRecordingFormat(format);
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  void addRecordingCueMarker({
    String? deckId,
    String? title,
    String? performer,
  }) {
    final targetDeck = deckId == 'B'
        ? ctx.deckB
        : (deckId == 'A'
              ? ctx.deckA
              : (ctx.crossfader.position > 0.0 ? ctx.deckB : ctx.deckA));
    ctx.orchestrator.addRecordingCueMarker(
      deckId: targetDeck.deckId,
      title: title ?? targetDeck.trackTitle,
      performer: performer ?? targetDeck.artist,
      source: 'manual',
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  String buildRecordingCueSheet({
    String audioFileName = 'dj_session.wav',
    String sessionTitle = 'Tunner Live DJ Set',
    String sessionPerformer = 'Tunner DJ',
  }) {
    return ctx.orchestrator.buildRecordingCueSheet(
      audioFileName: audioFileName,
      sessionTitle: sessionTitle,
      sessionPerformer: sessionPerformer,
    );
  }

  Uint8List? stopRecording() {
    ctx.orchestrator.stopRecording();
    final consolidated = ctx.orchestrator.consolidateRecordingBuffer();
    if (consolidated.isEmpty) {
      ctx.lastRecordedWavBytes = null;
      ctx.lastRecordedCueSheet = null;
      if (!ctx.isDisposed) ctx.notifyListeners();
      return null;
    }
    ctx.lastRecordedWavBytes = CanonicalWavCodec.encodeInterleaved(
      samples: consolidated,
      sampleRate: ctx.audioProcessor.sampleRate,
      numChannels: 1,
      format: ctx.recorder.format.wavFormat,
    );
    ctx.lastRecordedCueSheet = buildRecordingCueSheet(
      audioFileName: ctx.lastRecordedAudioFileName ?? 'dj_session.wav',
    );
    if (!ctx.isDisposed) ctx.notifyListeners();
    return ctx.lastRecordedWavBytes;
  }

  void clearRecording() {
    ctx.orchestrator.clearRecording();
    ctx.lastRecordedWavBytes = null;
    ctx.lastRecordedCueSheet = null;
    ctx.lastRecordedAudioFileName = null;
    if (!ctx.isDisposed) ctx.notifyListeners();
  }

  Future<bool> exportTrackHistory(DjTrackHistoryFormat format) async {
    final history = ctx.orchestrator.trackHistory;
    if (history.entries.isEmpty ||
        (format == DjTrackHistoryFormat.m3u && !history.hasPlayablePaths)) {
      return false;
    }
    final filename =
        'dj_history_${DateTime.now().microsecondsSinceEpoch}.${format.name}';
    try {
      await ctx.fileSystemRepository.saveFile(
        relativePath: filename,
        bytes: Uint8List.fromList(utf8.encode(history.export(format))),
      );
      return true;
    } catch (error) {
      ctx.logger.warning(
        'DjTrackHistory',
        'No se pudo guardar el historial: $error',
      );
      return false;
    }
  }

  /// Persiste la última sesión como WAV (24-bit por defecto) y su cue sheet `.cue`
  /// dentro del workspace configurado.
  /// [relativePath] usa el espacio lógico del repositorio, no una ruta del host.
  Future<bool> saveRecordingToDisk(
    String relativePath, {
    bool includeCueSheet = true,
  }) async {
    final bytes = ctx.lastRecordedWavBytes ?? stopRecording();
    if (bytes == null || bytes.isEmpty) return false;
    try {
      await ctx.fileSystemRepository.saveFile(
        relativePath: relativePath,
        bytes: bytes,
      );
      final audioFileName = DjSessionCueSheet.fileBasename(relativePath);
      ctx.lastRecordedAudioFileName = audioFileName;
      if (includeCueSheet) {
        final cueContent = buildRecordingCueSheet(audioFileName: audioFileName);
        ctx.lastRecordedCueSheet = cueContent;
        final cuePath = DjSessionCueSheet.companionCuePath(relativePath);
        await ctx.fileSystemRepository.saveFile(
          relativePath: cuePath,
          bytes: Uint8List.fromList(utf8.encode(cueContent)),
        );
      }
      return true;
    } catch (e) {
      ctx.logger.warning(
        'DjConsoleViewModel',
        'Error al guardar mezcla WAV en disco: $e',
      );
      return false;
    }
  }

  /// Exporta únicamente el archivo `.cue` de la sesión grabada actual.
  Future<bool> exportRecordingCueSheet(
    String relativePath, {
    String? audioFileName,
  }) async {
    if (ctx.recorder.cueMarkers.isEmpty) return false;
    final targetAudio =
        audioFileName ?? ctx.lastRecordedAudioFileName ?? 'dj_session.wav';
    final cueContent = buildRecordingCueSheet(audioFileName: targetAudio);
    ctx.lastRecordedCueSheet = cueContent;
    try {
      await ctx.fileSystemRepository.saveFile(
        relativePath: relativePath,
        bytes: Uint8List.fromList(utf8.encode(cueContent)),
      );
      return true;
    } catch (e) {
      ctx.logger.warning(
        'DjConsoleViewModel',
        'Error al exportar cue sheet: $e',
      );
      return false;
    }
  }
}
