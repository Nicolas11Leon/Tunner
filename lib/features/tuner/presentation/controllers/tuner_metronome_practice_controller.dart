import '../../../practice_evaluator/domain/note_evaluation_entity.dart';
import '../../../practice_evaluator/domain/score_attack_matcher.dart';
import '../../../pedagogy/domain/slow_practice_progression.dart';
import 'slow_practice_session_controller.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:tunner/core/music_domain/note_entity.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import '../../../../core/domain/theory/theory.dart' as theory;
import '../../../metronome/domain/i_metronome_service.dart';
import '../../../practice_evaluator/domain/rhythm_timing_feedback.dart';
import '../../../sheet_music/presentation/real_sheet_music_painter.dart';
import 'tuner_vm_context.dart';
import 'practice_report_coordinator.dart';

/// Controlador cohesivo responsable del metrónomo, transporte de partitura,
/// tap tempo, evaluación de práctica en tiempo real, Smart Wait,
/// auto-grabación, rampa progresiva de BPM y rutina de calentamiento.
class TunerMetronomePracticeController {
  final TunerVmContext _ctx;

  TunerMetronomePracticeController(this._ctx);

  late final _reports = PracticeReportCoordinator(_ctx);

  final Stopwatch _tickClock = Stopwatch();
  final Stopwatch _onsetClock = Stopwatch()..start();
  final RhythmOnsetTracker _onsets = RhythmOnsetTracker();
  final ScoreAttackMatcher _scoreAttacks = ScoreAttackMatcher();
  int _scoreSuccesses = 0;
  late final SlowPracticeSessionController _slowPractice =
      SlowPracticeSessionController(_ctx, updateBpm);

  void handleRhythmPitchFrame() {
    if (!_ctx.isPracticeMode ||
        !_ctx.isMetronomePlaying ||
        _ctx.isCountingIn ||
        _ctx.currentSubTick < 0) {
      _onsets.reset();
      return;
    }
    if (!_onsets.observe(_ctx.noteName, _onsetClock.elapsedMicroseconds)) {
      return;
    }
    final tempo = theory.TempoMap.constant(math.max(20, _ctx.bpm).toDouble());
    final msPerTick = theory.ticksToMs(
      _ctx.activePackage.score.tickToPpq960Scale,
      tempo,
    );
    final positionMs =
        _ctx.currentSubTick * msPerTick +
        _tickClock.elapsedMicroseconds / 1000.0;
    _scoreAttacks.observe(
      positionMs: positionMs,
      msPerTick: msPerTick,
      notes: _ctx.currentMeasureNotes,
      noteName: _ctx.noteName,
      frequency: _ctx.frequency,
      cents: _ctx.cents,
    );
    final feedback = RhythmTimingFeedback.nearest(
      positionMs: positionMs,
      msPerTick: msPerTick,
      onsetTicks: _ctx.currentMeasureNotes
          .where(
            (note) =>
                !note.isRest &&
                _ctx.transpositionService
                        .getSoundingNote(note.noteName, _ctx.activeInstrument)
                        .toLowerCase() ==
                    _ctx.noteName.toLowerCase(),
          )
          .map((note) => note.startTick),
    );
    if (feedback == null) return;
    _ctx.addMeasureRecord(
      _ctx.currentSubTick,
      PlayedRecord(
        _ctx.noteName,
        _ctx.cents,
        _ctx.isNoteCorrect,
        timingDeltaMs: feedback.deltaMs,
        timingObservedAt: DateTime.now(),
      ),
    );
    _ctx.notifyListeners();
  }

  static const List<int> _circleOfFifthsKeys = [
    0,
    7,
    2,
    9,
    4,
    11,
    6,
    1,
    8,
    3,
    10,
    5,
  ];

  void handleMetronomeSubTick(int subTick) {
    _tickClock
      ..reset()
      ..start();
    final ts = _ctx.currentMeasureTimeSignature;
    final int beatTicks =
        (ts.denominator == 8 && ts.numerator >= 6 && ts.numerator % 3 == 0)
        ? 6
        : (ts.denominator == 8 ? 2 : (ts.denominator == 2 ? 8 : 4));
    final int countInBeats = (ts.totalTicks / beatTicks).round().clamp(1, 16);

    if (_ctx.isCountingIn) {
      if (subTick % beatTicks == 0) {
        final metroGain = _ctx.mixerConsole.getEffectiveGain(
          _ctx.mixerConsole.metronomeTrack.id,
        );
        if (metroGain > 0.001) {
          _ctx.echoSuppressor.notifyClickEmitted();
          unawaited(
            _ctx.audioSynthesizer.playMetronomeClick(
              isDownbeat: _ctx.countInBeat == 1,
              volume: metroGain,
            ),
          );
        }
        _ctx.countInBeat++;
        if (_ctx.countInBeat > countInBeats) {
          _ctx.isCountingIn = false;
          final maxMeasures = _ctx.activePackage.totalMeasures > 0
              ? _ctx.activePackage.totalMeasures
              : 1;
          final loopStart =
              (_ctx.scorePlaybackCoordinator.loopStartMeasureIndex ?? 0).clamp(
                0,
                maxMeasures - 1,
              );
          _ctx.currentMeasureIndex =
              _ctx.scorePlaybackCoordinator.isMeasureLoopActive ? loopStart : 0;
          _ctx.currentSubTick = -1;
          _ctx.measureHistory.clear();
          updateExpectedNoteForTick(0);
        }
      }
    } else {
      if (_ctx.isSmartWaitEnabled &&
          _ctx.isPracticeMode &&
          _ctx.expectedNote != null &&
          !_ctx.expectedNote!.isRest &&
          _ctx.expectedNote!.noteName != '--' &&
          !_ctx.isNoteCorrect) {
        if (_ctx.currentSubTick == -1) {
          _ctx.currentSubTick = subTick;
          updateExpectedNoteForTick(subTick);
          validatePerformance();
        }
        _ctx.notifyListeners();
        return;
      }

      if (_ctx.currentSubTick != -1 && subTick == 0) {
        final maxMeasures = _ctx.activePackage.totalMeasures > 0
            ? _ctx.activePackage.totalMeasures
            : 1;
        final loopStart =
            (_ctx.scorePlaybackCoordinator.loopStartMeasureIndex ?? 0).clamp(
              0,
              maxMeasures - 1,
            );
        final loopEnd =
            (_ctx.scorePlaybackCoordinator.loopEndMeasureIndex ??
                    (maxMeasures - 1))
                .clamp(loopStart, maxMeasures - 1);
        final int nextIndex;
        if (_ctx.scorePlaybackCoordinator.isMeasureLoopActive) {
          nextIndex =
              (_ctx.currentMeasureIndex >= loopEnd ||
                  _ctx.currentMeasureIndex < loopStart)
              ? loopStart
              : _ctx.currentMeasureIndex + 1;
        } else {
          nextIndex = (_ctx.currentMeasureIndex + 1) % maxMeasures;
        }

        finalizePendingNoteEvaluation();
        _scoreAttacks.clear();
        if (!_ctx.scorePlaybackCoordinator.isMeasureLoopActive &&
            _ctx.isPracticeMode &&
            nextIndex == 0) {
          final progression = _ctx.slowPractice;
          if (progression != null) {
            final valid = _ctx.slowPracticePassValid;
            _ctx.slowPracticePassValid = true;
            final report = _reports.generate();
            _ctx.activeEvaluations.clear();
            unawaited(
              report.then((result) {
                if (!_ctx.isDisposed &&
                    identical(_ctx.slowPractice, progression)) {
                  _slowPractice.recordCompletedPass(result, valid);
                }
              }),
            );
          } else if (_ctx.activeEvaluations.isNotEmpty) {
            unawaited(generatePracticeReport());
          }
        }

        _ctx.currentMeasureIndex = nextIndex;
        _ctx.measureHistory.clear();
      }

      _ctx.currentSubTick = subTick;
      updateExpectedNoteForTick(subTick);

      if (_ctx.isScorePlaybackEnabled) {
        final tempoMap = theory.TempoMap.constant(_ctx.bpm.toDouble());
        final scale = _ctx.activePackage.score.tickToPpq960Scale;
        final msPerTick = theory.ticksToMs(scale, tempoMap);
        final activeNotes = _ctx.currentMeasureNotes.where(
          (n) => !n.isRest && n.startTick == subTick,
        );
        final leadTrackId = _ctx.activePackage.tracks.isNotEmpty
            ? _ctx.activePackage.tracks.first.id
            : 'voice';
        final voiceGain = _ctx.mixerConsole.getEffectiveGain(leadTrackId);

        if (voiceGain > 0.001) {
          for (final note in activeNotes) {
            final noteName = note.noteName;
            if (noteName != '--' &&
                noteName.toLowerCase() != 'rest' &&
                noteName.isNotEmpty) {
              final freq = NoteEntity.frequencyForNote(
                noteName,
                a4Ref: _ctx.referencePitch,
              );
              if (freq > 20.0) {
                final durationMs = (note.durationTicks * msPerTick).round();
                unawaited(
                  _ctx.audioSynthesizer.playNoteTone(
                    frequency: freq,
                    duration: Duration(milliseconds: durationMs),
                    volume: voiceGain,
                  ),
                );
              }
            }
          }
        }
      }

      if (subTick % beatTicks == 0) {
        final metroGain = _ctx.mixerConsole.getEffectiveGain(
          _ctx.mixerConsole.metronomeTrack.id,
        );
        if (metroGain > 0.001) {
          _ctx.echoSuppressor.notifyClickEmitted();
          unawaited(
            _ctx.audioSynthesizer.playMetronomeClick(
              isDownbeat: subTick == 0,
              volume: metroGain,
            ),
          );
        }
      }
    }

    validatePerformance();
    _ctx.notifyListeners();
  }

  void toggleMetronome() => unawaited(startSongWithCountIn());

  void stopSong() {
    finalizePendingNoteEvaluation();
    if (_ctx.isMetronomePlaying) {
      unawaited(startSongWithCountIn());
    }
  }

  void toggleScorePlayback() {
    _ctx.isScorePlaybackEnabled = !_ctx.isScorePlaybackEnabled;
    _ctx.notifyListeners();
  }

  void finalizePendingNoteEvaluation() {
    final pending = _ctx.lastEvaluatedNote;
    if (pending == null) return;
    _ctx.lastEvaluatedNote = null;

    if (!_ctx.isPracticeMode || pending.isRest || pending.noteName == '--') {
      _ctx.pendingFirstAttackTick = -1;
      _ctx.pendingInTuneTicks = 0;
      return;
    }

    final attack = _scoreAttacks.take(pending);
    final timingDeltaMs = attack?.deltaMs ?? 0;
    final sustainRatio =
        (_ctx.pendingInTuneTicks / math.max(1, pending.durationTicks)).clamp(
          0.0,
          1.0,
        );

    final soundingExpected = _ctx.transpositionService.getSoundingNote(
      pending.noteName,
      _ctx.activeInstrument,
    );
    final eval = _ctx.evaluatorService.evaluateNote(
      expectedNote: pending,
      soundingExpectedNoteName: soundingExpected,
      detectedNoteName: attack?.noteName ?? '--',
      detectedFrequency: attack?.frequency ?? 0,
      detectedCents: attack?.cents ?? 0,
      timingDeltaMs: timingDeltaMs,
      timingToleranceMs: AdaptiveScoreTiming.toleranceMs(_ctx.bpm),
      sustainRatio: sustainRatio,
      toleranceCents: _ctx.scaffoldingEngine.computeEffectiveTolerance(
        profile: _ctx.learnerProfile,
        consecutiveSuccesses: _scoreSuccesses,
      ),
    );
    _scoreSuccesses =
        eval.isHit && eval.timingCategory == NoteTimingCategory.onTime
        ? _scoreSuccesses + 1
        : 0;
    _ctx.activeEvaluations.add(eval);
    _ctx.vocalPedagogyController.recordMinusOneEvaluation(eval);

    _ctx.pendingFirstAttackTick = -1;
    _ctx.pendingInTuneTicks = 0;
    _ctx.pendingLastFreq = 0.0;
    _ctx.pendingLastCents = 0.0;
    _ctx.pendingLastNoteName = '--';
  }

  void updateExpectedNoteForTick(int tick) {
    final notes = _ctx.currentMeasureNotes;
    _ctx.expectedNote = notes.firstWhere(
      (n) => tick >= n.startTick && tick < (n.startTick + n.durationTicks),
      orElse: () =>
          HierarchicalNote(startTick: tick, durationTicks: 1, noteName: '--'),
    );

    if (!_ctx.isPracticeMode ||
        _ctx.expectedNote == null ||
        _ctx.isCountingIn) {
      return;
    }

    if (_ctx.expectedNote != _ctx.lastEvaluatedNote) {
      finalizePendingNoteEvaluation();
      _ctx.lastEvaluatedNote = _ctx.expectedNote;
      _ctx.pendingFirstAttackTick = -1;
      _ctx.pendingInTuneTicks = 0;
      _ctx.pendingLastFreq = 0.0;
      _ctx.pendingLastCents = 0.0;
      _ctx.pendingLastNoteName = '--';
    }

    if (_ctx.frequency > 20.0 && _ctx.noteName != '--') {
      if (_ctx.pendingFirstAttackTick < 0) {
        _ctx.pendingFirstAttackTick = tick;
      }
      _ctx.pendingLastFreq = _ctx.frequency;
      _ctx.pendingLastCents = _ctx.cents;
      _ctx.pendingLastNoteName = _ctx.noteName;

      final soundingExpected = _ctx.transpositionService.getSoundingNote(
        _ctx.expectedNote!.noteName,
        _ctx.activeInstrument,
      );
      if (_ctx.noteName == soundingExpected && _ctx.cents.abs() <= 25.0) {
        _ctx.pendingInTuneTicks++;
      }
    }
  }

  void validatePerformance() {
    if (_ctx.isCountingIn ||
        _ctx.expectedNote == null ||
        _ctx.currentSubTick == -1) {
      _ctx.isNoteCorrect = false;
      return;
    }

    if (_ctx.expectedNote!.isRest) {
      _ctx.isNoteCorrect = _ctx.noteName == '--' || _ctx.frequency < 50;
      _ctx.addMeasureRecord(
        _ctx.currentSubTick,
        PlayedRecord('', 0, _ctx.isNoteCorrect, isRest: true),
      );
    } else {
      final targetSoundingNote = _ctx.transpositionService.getSoundingNote(
        _ctx.expectedNote!.noteName,
        _ctx.activeInstrument,
      );

      if (_ctx.noteName == '--') {
        _ctx.isNoteCorrect = false;
      } else {
        _ctx.isNoteCorrect =
            _ctx.noteName.toLowerCase() == targetSoundingNote.toLowerCase();
      }

      if (_ctx.isNoteCorrect) {
        _ctx.addMeasureRecord(
          _ctx.currentSubTick,
          PlayedRecord(_ctx.noteName, _ctx.cents, true),
        );
      } else if (_ctx.noteName != '--') {
        _ctx.addMeasureRecord(
          _ctx.currentSubTick,
          PlayedRecord(_ctx.noteName, _ctx.cents, false),
        );
      }
    }
  }

  Future<void> startSongWithCountIn() async {
    if (_ctx.isMetronomePlaying) {
      _ctx.isMetronomePlaying = false;
      await _ctx.metronomeService.stop();
      if (_ctx.isPracticeMode && _ctx.activeEvaluations.isNotEmpty) {
        await generatePracticeReport();
      }
      resetSongState();
    } else {
      _ctx.isCountingIn = true;
      _ctx.countInBeat = 1;
      _ctx.currentSubTick = -1;
      _ctx.measureHistory.clear();
      _ctx.lastEvaluatedNote = null;
      _ctx.activeEvaluations.clear();
      _ctx.isMetronomePlaying = true;
      final ts = _ctx.currentMeasureTimeSignature;
      final metro = _ctx.metronomeService;
      if (metro is IMeteredMetronomeService) {
        await metro.startWithMeter(
          _ctx.bpm,
          ticksPerMeasure: ts.totalTicks,
          meterDenominator: ts.denominator,
        );
      } else {
        await metro.start(_ctx.bpm, ticksPerMeasure: ts.totalTicks);
      }
    }
    _ctx.notifyListeners();
  }

  void togglePracticeMode() {
    _ctx.isPracticeMode = !_ctx.isPracticeMode;
    if (_ctx.isPracticeMode) {
      _ctx.activeEvaluations.clear();
      _ctx.lastEvaluatedNote = null;
    }
    _ctx.notifyListeners();
  }

  void toggleSmartWait() {
    _ctx.isSmartWaitEnabled = !_ctx.isSmartWaitEnabled;
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  Future<void> generatePracticeReport() async {
    await _reports.generate();
  }

  Future<void> completeManualPracticeSession() => generatePracticeReport();

  Future<void> toggleSlowPractice() async {
    final existing = _ctx.slowPractice;
    if (_ctx.isMetronomePlaying) await startSongWithCountIn();
    if (existing != null) {
      _ctx.slowPractice = null;
      _ctx.isPracticeMode = _ctx.slowPracticePreviousMode;
      updateBpm(existing.targetBpm);
      return;
    }
    final progression = SlowPracticeProgression(_ctx.bpm);
    _ctx.slowPracticePreviousMode = _ctx.isPracticeMode;
    _ctx.slowPractice = progression;
    _ctx.slowPracticePassValid = true;
    _ctx.isPracticeMode = true;
    resetSongState();
    updateBpm(progression.bpm);
    await startSongWithCountIn();
  }

  void updateBpm(int newBpm) {
    _ctx.bpm = newBpm.clamp(20, 300);
    _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();
    if (_ctx.isMetronomePlaying) {
      final ts = _ctx.currentMeasureTimeSignature;
      unawaited(
        _ctx.metronomeService.stop().then((_) {
          if (_ctx.isMetronomePlaying && !_ctx.isDisposed) {
            final metro = _ctx.metronomeService;
            if (metro is IMeteredMetronomeService) {
              unawaited(
                metro.startWithMeter(
                  _ctx.bpm,
                  ticksPerMeasure: ts.totalTicks,
                  meterDenominator: ts.denominator,
                ),
              );
            } else {
              unawaited(metro.start(_ctx.bpm, ticksPerMeasure: ts.totalTicks));
            }
          }
        }),
      );
    }
    unawaited(_ctx.triggerAutoSave());
    _ctx.notifyListeners();
  }

  void incrementBpm([int step = 1]) => updateBpm(_ctx.bpm + step);
  void decrementBpm([int step = 1]) => updateBpm(_ctx.bpm - step);

  void recordTapTempo([int? timestampMs]) {
    final result = _ctx.tapTempoEngine.recordTap(timestampMs);
    _ctx.lastTapTempoResult = result;
    if (result.isCalibrated) {
      updateBpm(result.bpm);
    } else {
      _ctx.notifyListeners();
    }
  }

  void resetTapTempo() {
    _ctx.tapTempoEngine.reset();
    _ctx.lastTapTempoResult = null;
    _ctx.notifyListeners();
  }

  void resetSongState() {
    _onsets.reset();
    _scoreAttacks.clear();
    _scoreSuccesses = 0;
    _tickClock.stop();
    _ctx.isCountingIn = false;
    _ctx.countInBeat = 0;
    _ctx.currentSubTick = -1;
    _ctx.currentMeasureIndex = 0;
    _ctx.measureHistory.clear();
    _ctx.lastEvaluatedNote = null;
    _ctx.activeEvaluations.clear();
  }

  void selectMeasure(int measureIndex) {
    final maxMeasures = _ctx.activePackage.totalMeasures;
    if (measureIndex >= 0 && measureIndex < maxMeasures) {
      if (_ctx.slowPractice != null) _ctx.slowPracticePassValid = false;
      _ctx.currentMeasureIndex = measureIndex;
      _ctx.currentSubTick = -1;
      _ctx.measureHistory.clear();
      _ctx.lastEvaluatedNote = null;
      _ctx.notifyListeners();
    }
  }

  void nextMeasure() {
    final maxMeasures = _ctx.activePackage.totalMeasures;
    selectMeasure((_ctx.currentMeasureIndex + 1) % maxMeasures);
  }

  void previousMeasure() {
    final maxMeasures = _ctx.activePackage.totalMeasures;
    selectMeasure((_ctx.currentMeasureIndex - 1 + maxMeasures) % maxMeasures);
  }

  void setCustomTimeSignature(TimeSignature? signature) {
    _ctx.customTimeSignatureOverride = signature;
    final wasPlaying = _ctx.isMetronomePlaying;
    resetSongState();
    if (wasPlaying) {
      _ctx.isMetronomePlaying = true;
      final ts = _ctx.currentMeasureTimeSignature;
      unawaited(
        _ctx.metronomeService.stop().then((_) {
          if (_ctx.isMetronomePlaying && !_ctx.isDisposed) {
            final metro = _ctx.metronomeService;
            if (metro is IMeteredMetronomeService) {
              unawaited(
                metro.startWithMeter(
                  _ctx.bpm,
                  ticksPerMeasure: ts.totalTicks,
                  meterDenominator: ts.denominator,
                ),
              );
            } else {
              unawaited(metro.start(_ctx.bpm, ticksPerMeasure: ts.totalTicks));
            }
          }
        }),
      );
    }
    _ctx.notifyListeners();
  }

  void armAutoRecord() {
    _ctx.isAutoRecordArmed = true;
    if (!_ctx.isRecording) {
      unawaited(_ctx.onToggleRecording?.call() ?? Future<void>.value());
    }
    _ctx.notifyListeners();
  }

  void disarmAutoRecord() {
    _ctx.isAutoRecordArmed = false;
    _ctx.notifyListeners();
  }

  void startProgressiveBpmRamp({int stepBpm = 2, int measuresInterval = 4}) {
    stopProgressiveBpmRamp();
    _ctx.isBpmRampActive = true;
    if (!_ctx.isMetronomePlaying) {
      toggleMetronome();
    }
    void scheduleNextRamp() {
      if (!_ctx.isBpmRampActive) return;
      final secondsPerMeasure =
          (60.0 / math.max(30.0, _ctx.bpm.toDouble())) * 4.0;
      final duration = Duration(
        milliseconds: (secondsPerMeasure * measuresInterval * 1000).toInt(),
      );
      _ctx.bpmRampTimer?.cancel();
      _ctx.bpmRampTimer = Timer(duration, () {
        if (!_ctx.isBpmRampActive) return;
        incrementBpm(stepBpm);
        scheduleNextRamp();
      });
    }

    scheduleNextRamp();
    _ctx.notifyListeners();
  }

  void stopProgressiveBpmRamp() {
    _ctx.bpmRampTimer?.cancel();
    _ctx.bpmRampTimer = null;
    _ctx.isBpmRampActive = false;
    _ctx.notifyListeners();
  }

  void startGuidedWarmupRoutine() {
    _ctx.warmupTimer?.cancel();
    _ctx.isWarmupActive = true;
    _ctx.warmupRemainingSeconds = 300;
    _ctx.warmupStepIndex = 0;
    _ctx.droneConfig = _ctx.droneConfig.copyWith(
      rootNoteIndex: _circleOfFifthsKeys[0],
      includeFifth: true,
    );
    if (!_ctx.isRecording) {
      unawaited(_ctx.onToggleRecording?.call() ?? Future<void>.value());
    }
    if (!_ctx.audioSynthesizer.isDroneLoopPlaying) {
      unawaited(_ctx.onToggleDrone?.call() ?? Future<void>.value());
    } else {
      unawaited(_ctx.onRefreshDronePlayback?.call() ?? Future<void>.value());
    }
    _ctx.warmupTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_ctx.isWarmupActive) return;
      _ctx.warmupRemainingSeconds--;
      if (_ctx.warmupRemainingSeconds <= 0) {
        stopGuidedWarmupRoutine();
        return;
      }
      final elapsed = 300 - _ctx.warmupRemainingSeconds;
      final nextStep = (elapsed ~/ 25).clamp(0, _circleOfFifthsKeys.length - 1);
      if (nextStep != _ctx.warmupStepIndex) {
        _ctx.warmupStepIndex = nextStep;
        _ctx.droneConfig = _ctx.droneConfig.copyWith(
          rootNoteIndex: _circleOfFifthsKeys[nextStep],
          includeFifth: true,
        );
        if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
          unawaited(
            _ctx.onRefreshDronePlayback?.call() ?? Future<void>.value(),
          );
        }
      }
      _ctx.notifyListeners();
    });
    _ctx.notifyListeners();
  }

  void stopGuidedWarmupRoutine() {
    _ctx.warmupTimer?.cancel();
    _ctx.warmupTimer = null;
    _ctx.isWarmupActive = false;
    _ctx.warmupRemainingSeconds = 0;
    if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
      unawaited(_ctx.onToggleDrone?.call() ?? Future<void>.value());
    }
    _ctx.notifyListeners();
  }
}
