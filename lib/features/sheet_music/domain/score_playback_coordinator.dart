import 'dart:async';
import 'dart:math' as math;
import '../../../core/domain/theory/theory.dart';
import '../../audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'score_articulation_engine.dart';
import 'score_dynamics_engine.dart';

/// Coordinador de reproducción y audición acústica entre el árbol jerárquico de partitura
/// ([HierarchicalScore]), el grupo de voces de síntesis ([PolyphonicVoicePool]) y el transporte maestro.
///
/// Responsabilidades:
/// 1. Audición Táctil Inmediata (*Tap-to-Listen*): Dispara la nota acústica con envolvente ADSR suave
///    cuando el usuario presiona o selecciona una nota en el pentagrama.
/// 2. Secuenciador Métrico de Sub-Ticks: Recorre las medidas a 60/120 FPS disparando eventos `noteOn` y `noteOff`
///    en fase temporal exacta basada en el tempo (BPM).
class ScorePlaybackCoordinator {
  final PolyphonicVoicePool voicePool;

  /// Reloj externo opcional para la práctica guiada.
  double? Function()? externalSubTick;

  Timer? _playbackTimer;
  final Stopwatch _clockStopwatch = Stopwatch();
  int _scheduledTickCount = 0;
  int _tickIntervalUs = 125000;
  bool _isPlaying = false;
  int _currentMeasureIndex = 0;
  int _currentSubTick = 0;
  double _bpm = 120.0;

  int? _loopStartMeasureIndex;
  int? _loopEndMeasureIndex;
  bool _waitForNoteMode = false;
  int _loopIterationCount = 0;

  HierarchicalScore? _activeScore;
  TempoMap? _tempoMapOverride;
  ScoreDynamicsTimeline? _dynamicsTimeline;
  final Map<int, Timer> _activePreviewTimers = {};
  final Map<int, int> _activeTrillMidi = {};

  // Callbacks de notificación
  void Function(int measureIndex, int subTick)? onTick;
  void Function()? onPlaybackStarted;
  void Function()? onPlaybackStopped;

  ScorePlaybackCoordinator({
    required this.voicePool,
    double initialBpm = 120.0,
    TempoMap? tempoMap,
  }) : _bpm = math.max(20.0, initialBpm),
       _tempoMapOverride = tempoMap {
    _tickIntervalUs = _computeTickIntervalUs(
      ticksToScale: legacyTickToPpq960Factor,
      tempoMap: effectiveTempoMap,
    );
  }

  // Getters
  bool get isPlaying => _isPlaying || externalSubTick?.call() != null;
  int get currentMeasureIndex => _currentMeasureIndex;
  int get currentSubTick => _currentSubTick;

  /// Fractional position between the current and next transport tick.
  double get interpolatedSubTick {
    if (!_isPlaying) {
      return externalSubTick?.call() ?? _currentSubTick.toDouble();
    }
    if (_tickIntervalUs <= 0) return _currentSubTick.toDouble();
    final fraction =
        (_clockStopwatch.elapsedMicroseconds / _tickIntervalUs -
                _scheduledTickCount)
            .clamp(0.0, 1.0);
    return _currentSubTick + fraction;
  }

  double get bpm => _bpm;
  int get tickIntervalUs => _tickIntervalUs;
  TempoMap get effectiveTempoMap =>
      _tempoMapOverride ?? _activeScore?.tempoMap ?? TempoMap.constant(_bpm);
  HierarchicalScore? get activeScore => _activeScore;
  int? get loopStartMeasureIndex => _loopStartMeasureIndex;
  int? get loopEndMeasureIndex => _loopEndMeasureIndex;
  bool get isMeasureLoopActive =>
      _loopStartMeasureIndex != null && _loopEndMeasureIndex != null;
  bool get waitForNoteMode => _waitForNoteMode;
  int get loopIterationCount => _loopIterationCount;

  /// Configura y activa el bucle A-B por rango de compases.
  void setMeasureLoopRange(int startMeasureIndex, int endMeasureIndex) {
    final normStart = math.max(0, math.min(startMeasureIndex, endMeasureIndex));
    final normEnd = math.max(0, math.max(startMeasureIndex, endMeasureIndex));
    _loopStartMeasureIndex = normStart;
    _loopEndMeasureIndex = normEnd;
    _loopIterationCount = 0;
  }

  /// Limpia y desactiva el bucle A-B por rango de compases.
  void clearMeasureLoop() {
    _loopStartMeasureIndex = null;
    _loopEndMeasureIndex = null;
    _loopIterationCount = 0;
  }

  /// Configures a [ScoreDynamicsTimeline] (pp..fff, crescendo, diminuendo)
  /// to modulate note-on velocities during score playback.
  void setDynamicsTimeline(ScoreDynamicsTimeline? timeline) {
    _dynamicsTimeline = timeline;
  }

  ScoreDynamicsTimeline? get dynamicsTimeline => _dynamicsTimeline;

  /// Activa o desactiva el modo Wait-For-Note (Espera Activa estilo Yousician/SmartMusic).
  void setWaitForNoteMode(bool enabled) {
    _waitForNoteMode = enabled;
  }

  set bpm(double newBpm) {
    _bpm = math.max(20.0, newBpm);
    _tempoMapOverride = null;
    _tickIntervalUs = _computeTickIntervalUs(
      ticksToScale: _activeScore?.tickToPpq960Scale ?? legacyTickToPpq960Factor,
      tempoMap: effectiveTempoMap,
    );
    if (_isPlaying) {
      _restartTimer();
    }
  }

  void setTempoMap(TempoMap? tempoMap) {
    _tempoMapOverride = tempoMap;
    _tickIntervalUs = _computeTickIntervalUs(
      ticksToScale: _activeScore?.tickToPpq960Scale ?? legacyTickToPpq960Factor,
      tempoMap: effectiveTempoMap,
    );
    if (_isPlaying) {
      _restartTimer();
    }
  }

  static int _computeTickIntervalUs({
    required int ticksToScale,
    required TempoMap tempoMap,
  }) {
    final ms = ticksToMs(ticksToScale, tempoMap);
    final rawUs = (ms * 1000.0).round();
    final minUs = ticksToScale >= legacyTickToPpq960Factor ? 10000 : 500;
    return math.max(minUs, rawUs);
  }

  /// Convierte un nombre de nota musical al numero MIDI estandar (0..127)
  /// delegando en el conversor canonico [PitchConverter].
  /// Retorna `-1` si la cadena es vacia, representa silencio (`--`) o es invalida.
  static int noteNameToMidi(String noteName) {
    return PitchConverter.tryNoteNameToMidi(noteName) ?? -1;
  }

  /// Dispara una nota táctil individual para audición inmediata (*Tap-to-Listen*).
  void previewNote(
    HierarchicalNote note, {
    double durationSeconds = 0.45,
    double velocity = 0.8,
  }) {
    if (note.isRest || note.noteName.isEmpty) return;

    final midi = noteNameToMidi(note.noteName);
    if (midi < 0) return;

    // Cancelar cualquier timer previo para este mismo pitch
    _activePreviewTimers[midi]?.cancel();

    voicePool.noteOn(midi, velocity);

    // Liberar la nota al concluir la duración de pre-escucha
    _activePreviewTimers[midi] = Timer(
      Duration(milliseconds: (durationSeconds * 1000).round()),
      () {
        voicePool.noteOff(midi);
        _activePreviewTimers.remove(midi);
      },
    );
  }

  /// Inicia la reproducción sincronizada de la partitura.
  void startPlayback({
    required HierarchicalScore score,
    int startMeasure = 0,
    int startSubTick = 0,
  }) {
    _activeScore = score;
    _currentMeasureIndex = startMeasure.clamp(
      0,
      math.max(0, score.measures.length - 1),
    );
    _currentSubTick = startSubTick;
    _isPlaying = true;

    onPlaybackStarted?.call();
    _restartTimer();
    _processCurrentTick();
  }

  /// Pausa la reproducción manteniendo la posición actual del playhead.
  void pausePlayback() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
    _clockStopwatch.stop();
    _isPlaying = false;
    for (final timer in _activePreviewTimers.values) {
      timer.cancel();
    }
    _activePreviewTimers.clear();
    voicePool.allNotesOff();
    onPlaybackStopped?.call();
  }

  /// Detiene la reproducción y rebobina el cursor al inicio de la partitura.
  void stopPlayback() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
    _clockStopwatch.stop();
    _clockStopwatch.reset();
    _scheduledTickCount = 0;
    _isPlaying = false;
    _currentMeasureIndex = 0;
    _currentSubTick = 0;
    for (final timer in _activePreviewTimers.values) {
      timer.cancel();
    }
    _activePreviewTimers.clear();
    voicePool.panic();
    onTick?.call(0, 0);
    onPlaybackStopped?.call();
  }

  void _restartTimer() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
    final scale = _activeScore?.tickToPpq960Scale ?? legacyTickToPpq960Factor;
    _tickIntervalUs = _computeTickIntervalUs(
      ticksToScale: scale,
      tempoMap: effectiveTempoMap,
    );
    _scheduledTickCount = 0;
    _clockStopwatch
      ..reset()
      ..start();

    _scheduleNextClockPulse();
  }

  void _scheduleNextClockPulse() {
    if (!_isPlaying) return;
    final nextDeadlineUs = (_scheduledTickCount + 1) * _tickIntervalUs;
    final remainingUs = math.max(
      1000,
      nextDeadlineUs - _clockStopwatch.elapsedMicroseconds,
    );
    _playbackTimer = Timer(Duration(microseconds: remainingUs), _onClockPulse);
  }

  void _onClockPulse() {
    if (!_isPlaying) return;
    final elapsedUs = _clockStopwatch.elapsedMicroseconds;
    while (_isPlaying &&
        elapsedUs >= (_scheduledTickCount + 1) * _tickIntervalUs) {
      _scheduledTickCount++;
      _advanceTick();
    }
    if (_isPlaying) {
      _scheduleNextClockPulse();
    }
  }

  /// Avanza un sub-tick en el secuenciador métrico, evaluando límites de compás y bucles A-B.
  void advanceTick() => _advanceTick();

  void _advanceTick() {
    if (!_isPlaying || _activeScore == null || _activeScore!.measures.isEmpty) {
      return;
    }

    final currentMeasure = _activeScore!.measures[_currentMeasureIndex];
    final totalTicks = currentMeasure.expectedTotalTicks;

    _currentSubTick++;
    if (_currentSubTick >= totalTicks) {
      // Despachar noteOff para notas que concluyen exactamente al final de este compás
      for (final note in currentMeasure.notes) {
        if (!note.isRest && note.endTick >= totalTicks) {
          final midi = noteNameToMidi(note.noteName);
          if (midi >= 0) {
            voicePool.noteOff(midi);
          }
        }
      }

      _currentSubTick = 0;
      if (isMeasureLoopActive &&
          _currentMeasureIndex >= _loopEndMeasureIndex!) {
        final maxMeasureIndex = math.max(0, _activeScore!.measures.length - 1);
        _currentMeasureIndex = _loopStartMeasureIndex!.clamp(
          0,
          maxMeasureIndex,
        );
        _loopIterationCount++;
      } else {
        _currentMeasureIndex++;
        if (_currentMeasureIndex >= _activeScore!.measures.length) {
          // Fin de la partitura
          stopPlayback();
          return;
        }
      }
    }

    _processCurrentTick();
  }

  void _processCurrentTick() {
    if (_activeScore == null || _activeScore!.measures.isEmpty) return;
    final currentMeasure = _activeScore!.measures[_currentMeasureIndex];

    // 1. Despachar noteOff para notas (con duración articulada) que concluyen en este sub-tick
    for (final note in currentMeasure.notes) {
      if (note.isRest) continue;
      final midi = noteNameToMidi(note.noteName);
      if (midi < 0) continue;
      final plan = ScoreArticulationEngine.planForNote(note);
      final effectiveEnd =
          note.startTick + plan.effectiveDurationTicks(note.durationTicks);
      if (effectiveEnd == _currentSubTick) {
        final activeTrill = _activeTrillMidi.remove(midi);
        voicePool.noteOff(activeTrill ?? midi);
      } else if (plan.isTrill &&
          _currentSubTick > note.startTick &&
          _currentSubTick < effectiveEnd) {
        final nextMidi = ScoreArticulationEngine.trillPitchAtTick(
          baseMidi: midi,
          elapsedTicks: _currentSubTick - note.startTick,
          upperSemitones: plan.trillUpperSemitones,
        );
        final prevMidi = _activeTrillMidi[midi] ?? midi;
        if (nextMidi != prevMidi) {
          voicePool.noteOff(prevMidi);
          voicePool.noteOn(
            nextMidi,
            (0.85 * plan.velocityMultiplier).clamp(0.0, 1.0),
          );
          _activeTrillMidi[midi] = nextMidi;
        }
      }
    }

    // 2. Despachar noteOn para notas que inician en este sub-tick
    final timelineVelocity =
        _dynamicsTimeline?.velocityAt(
          measureIndex: _currentMeasureIndex,
          subTick: _currentSubTick,
          ticksPerMeasure: currentMeasure.expectedTotalTicks,
        ) ??
        0.85;
    for (final note in currentMeasure.notes) {
      if (!note.isRest && note.startTick == _currentSubTick) {
        final midi = noteNameToMidi(note.noteName);
        if (midi >= 0) {
          final plan = ScoreArticulationEngine.planForNote(note);
          final baseVel = note.dynamicMarking != null
              ? ScoreDynamicLevel.parse(note.dynamicMarking!).normalizedGain
              : (note.velocity != null
                    ? (note.velocity! / 127.0).clamp(0.0, 1.0)
                    : timelineVelocity);
          final vel = (baseVel * plan.velocityMultiplier).clamp(0.0, 1.0);
          voicePool.noteOn(midi, vel);
          if (plan.isTrill) {
            _activeTrillMidi[midi] = midi;
          }
        }
      }
    }

    // Notificar actualización visual del playhead a los oyentes (60/120 FPS)
    onTick?.call(_currentMeasureIndex, _currentSubTick);
  }

  void dispose() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
    _clockStopwatch.stop();
    for (final timer in _activePreviewTimers.values) {
      timer.cancel();
    }
    _activePreviewTimers.clear();
    voicePool.panic();
  }
}
