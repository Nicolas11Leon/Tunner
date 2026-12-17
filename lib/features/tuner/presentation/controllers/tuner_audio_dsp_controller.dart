import 'dart:async';

import 'package:tunner/core/music_domain/note_entity.dart';
import 'package:tunner/core/music_domain/temperament_engine.dart';
import '../../../../core/audio/domain/i_studio_audio_input_engine.dart';
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../chord_analyzer/domain/chord_entity.dart';
import '../../domain/tuning_session_statistics.dart';
import '../../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../../domain/note_hold_detector.dart';
import '../acoustic_telemetry_bus.dart';
import '../tuner_acoustic_telemetry.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable de la captura de audio, listeners DSP,
/// temperamentos históricos, afinación de referencia y publicación de telemetría.
class TunerAudioDspController {
  final TunerVmContext _ctx;
  final _noteHold = NoteHoldDetector();
  final _holdClock = Stopwatch()..start();

  final ITuningStatisticsStore statisticsStore;
  final _statistics = TuningStatisticsAccumulator();

  TunerAudioDspController(this._ctx, this.statisticsStore);

  Future<void> finishStatistics() async {
    final session = _statistics.finish(DateTime.now());
    if (session == null) return;
    try {
      await statisticsStore.append(session);
    } catch (error, stack) {
      _ctx.logger.warning(
        'TunerViewModel',
        'No se pudo guardar la estadística de afinación',
        error: error,
        stackTrace: stack,
      );
    }
  }

  static String describeCaptureError(Object error) {
    if (error is MicrophonePermissionDeniedException) {
      return 'Permiso de microfono denegado. Habilitalo en la configuracion del sistema.';
    }
    if (error is TimeoutException) {
      return 'Tiempo de espera agotado al inicializar el procesador acustico DSP.';
    }
    return 'No se pudo iniciar la captura de microfono: $error';
  }

  void setAdaptiveAecEnabled(bool enabled) {
    if (_ctx.isAdaptiveAecEnabled == enabled) return;
    _ctx.isAdaptiveAecEnabled = enabled;
    _ctx.pitchService.setAecEnabled(enabled);
    _ctx.notifyListeners();
  }

  void clearCaptureErrorMessage() {
    if (_ctx.lastCaptureErrorMessage == null) return;
    _ctx.lastCaptureErrorMessage = null;
    _ctx.notifyListeners();
  }

  void initListeners() {
    _ctx.pitchService.onCaptureError = (error, stackTrace) {
      if (_ctx.isDisposed) return;
      _ctx.lastCaptureErrorMessage = describeCaptureError(error);
      if (error is MicrophonePermissionDeniedException ||
          error is TimeoutException ||
          error is StateError) {
        unawaited(finishStatistics());
        _ctx.isRecording = false;
        _ctx.frequency = 0.0;
        _ctx.noteName = '--';
        publishPitchTelemetry(immediate: true);
        updateTelemetry(immediate: true);
      }
      _ctx.notifyListeners();
    };

    _ctx.pitchService.onRmsLevelChanged = (rms) {
      _ctx.currentMicRmsLevel = rms;
      if (_ctx.isAutoRecordArmed &&
          !_ctx.recorderController.isAudioRecording &&
          rms >= 0.03) {
        _ctx.isAutoRecordArmed = false;
        unawaited(_ctx.recorderController.startPracticeRecording());
      }
      _ctx.telemetryBus.publishRms(rms);
      updateTelemetry();
    };

    _ctx.pitchService.onClarityDetected = (clarity) {
      _ctx.lastClarity = clarity;
      _ctx.telemetryBus.publishClarity(clarity);
    };

    _ctx.pitchService.onAudioWindowCaptured = (window) {
      _ctx.latestAudioSamples = window;
      publishSpectrumTelemetry(
        window,
        sampleRateHz: _ctx.effectiveSampleRateHzValue,
        timbreAnalysis: _ctx.activeTimbreAnalysis,
      );
    };

    _ctx.pitchService.onSpectralAnalysis = (frame) {
      _ctx.onHandleWorkerSpectralAnalysis?.call(frame);
    };

    _ctx.pitchService.onPitchDetected = (pitch) {
      if (_ctx.echoSuppressor.shouldSuppressPitch(pitch)) {
        return;
      }

      _ctx.consecutiveSilenceChecks = 0;
      _ctx.frequency = pitch;
      if (_ctx.silenceTimer == null || !_ctx.silenceTimer!.isActive) {
        _ctx.silenceTimer = Timer(
          const Duration(milliseconds: 50),
          _onSilenceTimeout,
        );
      }
      final noteEntity = NoteEntity.fromFrequency(
        pitch,
        a4Ref: _ctx.referencePitch,
      );
      _ctx.noteName = noteEntity.name;
      if (_ctx.selectedTemperament.id == 'equal') {
        _ctx.cents = noteEntity.cents;
      } else {
        final targetFreq = _ctx.temperamentEngine.getTargetFrequency(
          midiNumber: noteEntity.midiNumber,
          temperament: _ctx.selectedTemperament,
          a4Ref: _ctx.referencePitch,
          rootKey: _ctx.temperamentRootKey,
          anchorA4: _ctx.anchorA4,
        );
        _ctx.cents = _ctx.temperamentEngine.calculateCentsDeviation(
          detectedFrequency: pitch,
          targetFrequency: targetFreq,
        );
      }

      _noteHold.observe(
        note: noteEntity.name,
        cents: _ctx.cents,
        elapsed: _holdClock.elapsed,
      );

      _statistics.observe(_ctx.activeInstrument.id, _ctx.cents);
      final diagnostic = _ctx.scaffoldingEngine.evaluateNote(
        centsDeviation: _ctx.cents,
        profile: _ctx.learnerProfile,
        consecutiveSuccesses: _ctx.consecutiveSuccesses,
        consecutiveErrors: _ctx.consecutiveErrors,
      );
      _ctx.lastPedagogicalDiagnostic = diagnostic;
      if (diagnostic.isInTune) {
        _ctx.consecutiveSuccesses++;
        _ctx.consecutiveErrors = 0;
      } else {
        _ctx.consecutiveErrors++;
        _ctx.consecutiveSuccesses = 0;
      }

      final transcribedPkg = _ctx.scoreEditorController
          .processLiveTranscriptionFrame(
            activePackage: _ctx.activePackage,
            pitchHz: pitch,
            clarity: _ctx.lastClarity > 0.0
                ? _ctx.lastClarity
                : (pitch > 20.0 ? 0.95 : 0.0),
            noteName: noteEntity.name,
          );
      if (transcribedPkg != null) {
        _ctx.activePackage = transcribedPkg;
        if (_ctx.activePackage.score.measures.isNotEmpty) {
          _ctx.currentMeasureIndex = _ctx
              .scoreEditorController
              .liveTranscriptionMeasureIndex
              .clamp(0, _ctx.activePackage.score.measures.length - 1);
        }
      }

      if (_ctx.isChordRecognitionActive && !_ctx.hasWorkerSpectralTelemetry) {
        _ctx.onUpdateChordFromPitch?.call(pitch);
      }

      if (_ctx.recorderController.isAudioRecording) {
        _ctx.recorderController.recordSampleForMultiTrack(
          pitch: pitch,
          cents: _ctx.cents,
          noteName: noteEntity.name,
          isAutoTuneEnabled: _ctx.vocalPedagogyController.isAutoTuneActive,
          autoTuneTargetHz:
              _ctx.vocalPedagogyController.lastAutoTuneResult.targetFrequencyHz,
          autoTuneCentsDev:
              _ctx.vocalPedagogyController.lastAutoTuneResult.centsDeviation,
          autoTuneTargetNote:
              _ctx.vocalPedagogyController.lastAutoTuneResult.targetNoteName,
          expectedNoteName: _ctx.expectedNote?.noteName,
          audioSamples: _ctx.latestAudioSamples,
        );
      }

      if (!_ctx.isVirtualLessonInputActive) {
        _ctx.vocalPedagogyController.processPitchFrame(
          pitchHz: pitch,
          cents: _ctx.cents,
          noteName: noteEntity.name,
        );
      }

      if (_ctx.isSmartInstrumentTuningActive && pitch > 20.0) {
        _ctx.onEvaluateSmartInstrumentFromPitch?.call(pitch);
      }

      _ctx.onValidatePerformance?.call();
      _ctx.onRhythmPitchFrame?.call();
      publishPitchTelemetry();
      if (_ctx.isChordRecognitionActive) {
        publishChordTelemetry();
      }
      updateTelemetry();
    };

    _ctx.metronomeService.onSubTick = (subTick) {
      _ctx.onMetronomeSubTick?.call(subTick);
    };

    _ctx.amplitudeSubscription = _ctx.recorderService.amplitudeStream.listen((
      peak,
    ) {
      if (_ctx.recorderController.isAudioRecording) {
        _ctx.recorderController.addWaveformPeak(peak);
        _ctx.notifyListeners();
      }
    });

    _ctx.positionSubscription = _ctx.playbackService.onPositionChanged.listen((
      pos,
    ) {
      _ctx.recorderController.updatePlaybackPosition(pos);
      _ctx.notifyListeners();
    });

    _ctx.durationSubscription = _ctx.playbackService.onDurationChanged.listen((
      dur,
    ) {
      _ctx.recorderController.updatePlaybackDuration(dur);
      _ctx.notifyListeners();
    });

    _ctx.completeSubscription = _ctx.playbackService.onPlayerComplete.listen((
      _,
    ) {
      _ctx.recorderController.markPlaybackComplete();
      _ctx.notifyListeners();
    });
  }

  void setTemperament(String temperamentId) {
    final target = TemperamentEngine.getById(temperamentId);
    if (_ctx.selectedTemperament.id != target.id) {
      _ctx.selectedTemperament = target;
      if (_ctx.frequency > 0) {
        recalculatePitchForActiveTemperament();
      }
      if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_ctx.onRefreshDronePlayback?.call() ?? Future<void>.value());
      }
      _ctx.notifyListeners();
      unawaited(_ctx.triggerAutoSave());
    }
  }

  void setTemperamentRoot(int rootKey) {
    final normalized = (rootKey % 12 + 12) % 12;
    if (_ctx.temperamentRootKey != normalized) {
      _ctx.temperamentRootKey = normalized;
      if (_ctx.frequency > 0) {
        recalculatePitchForActiveTemperament();
      }
      if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_ctx.onRefreshDronePlayback?.call() ?? Future<void>.value());
      }
      _ctx.notifyListeners();
      unawaited(_ctx.triggerAutoSave());
    }
  }

  void setAnchorA4(bool value) {
    if (_ctx.anchorA4 == value) return;
    _ctx.anchorA4 = value;
    if (_ctx.frequency > 0) {
      recalculatePitchForActiveTemperament();
    }
    _ctx.notifyListeners();
  }

  void recalculatePitchForActiveTemperament() {
    _noteHold.reset();
    final noteEntity = NoteEntity.fromFrequency(
      _ctx.frequency,
      a4Ref: _ctx.referencePitch,
    );
    _ctx.noteName = noteEntity.name;
    if (_ctx.selectedTemperament.id == 'equal') {
      _ctx.cents = noteEntity.cents;
    } else {
      final targetFreq = _ctx.temperamentEngine.getTargetFrequency(
        midiNumber: noteEntity.midiNumber,
        temperament: _ctx.selectedTemperament,
        a4Ref: _ctx.referencePitch,
        rootKey: _ctx.temperamentRootKey,
        anchorA4: _ctx.anchorA4,
      );
      _ctx.cents = _ctx.temperamentEngine.calculateCentsDeviation(
        detectedFrequency: _ctx.frequency,
        targetFrequency: targetFreq,
      );
    }
    publishPitchTelemetry(immediate: true);
    updateTelemetry(immediate: true);
  }

  void setReferencePitch(double pitch) {
    final clamped = pitch.clamp(415.0, 466.0);
    if ((_ctx.referencePitch - clamped).abs() > 0.01) {
      _ctx.referencePitch = clamped;
      _ctx.pitchService.setReferencePitch(_ctx.referencePitch);
      if (_ctx.frequency > 0) {
        recalculatePitchForActiveTemperament();
      }
      if (_ctx.audioSynthesizer.isDiapasonPlaying) {
        unawaited(_ctx.audioSynthesizer.startDiapasonTone(_ctx.referencePitch));
      }
      if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
        unawaited(_ctx.onRefreshDronePlayback?.call() ?? Future<void>.value());
      }
      _ctx.onValidatePerformance?.call();
      _ctx.notifyListeners();
      unawaited(_ctx.triggerAutoSave());
    }
  }

  void _onSilenceTimeout() {
    if (_ctx.isDisposed || !_ctx.isRecording) {
      _ctx.silenceTimer = null;
      return;
    }
    _ctx.consecutiveSilenceChecks++;
    if (_ctx.consecutiveSilenceChecks >= 7) {
      _ctx.frequency = 0.0;
      _ctx.noteName = '--';
      _ctx.cents = 0.0;
      _ctx.lastClarity = 0.0;
      _ctx.activeTimbreAnalysis = TimbreAnalysisResult.empty;
      _ctx.vocalPedagogyController.resetOnSilence();

      final silentPkg = _ctx.scoreEditorController
          .processLiveTranscriptionFrame(
            activePackage: _ctx.activePackage,
            pitchHz: 0.0,
            clarity: 0.0,
            noteName: '--',
          );
      if (silentPkg != null) {
        _ctx.activePackage = silentPkg;
      }

      if (_ctx.isChordRecognitionActive) {
        _ctx.recognizedChord = ChordEntity.none;
        _ctx.multiToneResult = PolyphonicMultiToneAnalysisResult.empty;
      }

      if (_ctx.recorderController.isAudioRecording) {
        _ctx.recorderController.recordSampleForMultiTrack(
          pitch: 0.0,
          cents: 0.0,
          noteName: '--',
          isAutoTuneEnabled: _ctx.vocalPedagogyController.isAutoTuneActive,
          autoTuneTargetHz:
              _ctx.vocalPedagogyController.lastAutoTuneResult.targetFrequencyHz,
          autoTuneCentsDev:
              _ctx.vocalPedagogyController.lastAutoTuneResult.centsDeviation,
          autoTuneTargetNote:
              _ctx.vocalPedagogyController.lastAutoTuneResult.targetNoteName,
          expectedNoteName: _ctx.expectedNote?.noteName,
          isSilent: true,
        );
      }

      _ctx.onValidatePerformance?.call();
      _ctx.onRhythmPitchFrame?.call();
      publishPitchTelemetry();
      _ctx.telemetryBus.publishClarity(_ctx.lastClarity);
      publishSpectrumTelemetry(
        const <double>[],
        sampleRateHz: _ctx.effectiveSampleRateHzValue,
        timbreAnalysis: TimbreAnalysisResult.empty,
      );
      if (_ctx.isChordRecognitionActive) {
        _ctx.recognizedChord = ChordEntity.none;
        publishChordTelemetry();
      }
      updateTelemetry();
      _ctx.silenceTimer = null;
    } else {
      _ctx.silenceTimer = Timer(
        const Duration(milliseconds: 50),
        _onSilenceTimeout,
      );
    }
  }

  Future<void> toggleRecording() async {
    if (_ctx.isRecording) {
      await _ctx.pitchService.stopRecording();
      await finishStatistics();
      _ctx.silenceTimer?.cancel();
      _ctx.silenceTimer = null;
      _ctx.isRecording = false;
      _ctx.frequency = 0.0;
      _ctx.noteName = '--';
      _ctx.hasWorkerSpectralTelemetry = false;
      _ctx.activeTimbreAnalysis = TimbreAnalysisResult.empty;
      publishSpectrumTelemetry(
        const <double>[],
        sampleRateHz: _ctx.effectiveSampleRateHzValue,
        timbreAnalysis: TimbreAnalysisResult.empty,
        immediate: true,
      );
    } else {
      _ctx.lastCaptureErrorMessage = null;
      _ctx.hasWorkerSpectralTelemetry = false;
      try {
        _ctx.pitchService.setChordRecognitionEnabled(
          _ctx.isChordRecognitionActive,
        );
        _ctx.pitchService.setAecEnabled(_ctx.isAdaptiveAecEnabled);
        _ctx.pitchService.setReferencePitch(_ctx.referencePitch);
        await _ctx.pitchService.startRecording();
        _ctx.effectiveSampleRateHz = _ctx.pitchService.effectiveSampleRate
            .toDouble();
        _ctx.isRecording = true;
        _statistics.start(DateTime.now());
        _ctx.consecutiveSilenceChecks = 0;
      } catch (e, st) {
        _ctx.isRecording = false;
        _ctx.frequency = 0.0;
        _ctx.noteName = '--';
        _ctx.lastCaptureErrorMessage = describeCaptureError(e);
        _ctx.logger.warning(
          'TunerViewModel',
          'Fallo al activar captura de microfono',
          error: e,
          stackTrace: st,
        );
      }
    }
    publishPitchTelemetry(immediate: true);
    updateTelemetry(immediate: true);
    _ctx.notifyListeners();
  }

  void publishPitchTelemetry({bool immediate = false}) {
    if (_ctx.isDisposed) return;
    _ctx.telemetryBus.publishPitch(
      AcousticPitchTelemetry(
        frequency: _ctx.frequency,
        cents: _ctx.cents,
        noteName: _ctx.noteName,
      ),
      immediate: immediate,
    );
  }

  void publishChordTelemetry({bool immediate = false}) {
    if (_ctx.isDisposed) return;
    _ctx.telemetryBus.publishChord(
      AcousticChordTelemetry(
        chord: _ctx.recognizedChord,
        chromaVector: _ctx.activeChromaVector,
        multiToneResult: _ctx.multiToneResult,
      ),
      immediate: immediate,
    );
  }

  void publishSpectrumTelemetry(
    List<double> samples, {
    double? sampleRateHz,
    TimbreAnalysisResult? timbreAnalysis,
    bool immediate = false,
  }) {
    if (_ctx.isDisposed) return;
    final double resolvedRate = sampleRateHz ?? _ctx.effectiveSampleRateHzValue;
    _ctx.telemetryBus.publishSpectrum(
      AcousticSpectrumTelemetry(
        audioSamples: samples,
        chromaVector: _ctx.activeChromaVector,
        sampleRateHz: resolvedRate,
        timbreAnalysis: timbreAnalysis ?? _ctx.activeTimbreAnalysis,
      ),
      immediate: immediate,
    );
  }

  void updateTelemetry({bool immediate = false}) {
    if (_ctx.isDisposed) return;
    if (!_ctx.isRecording || _ctx.frequency <= 0) _noteHold.reset();
    _ctx.telemetryBus.publishSnapshot(
      TunerAcousticTelemetry(
        frequency: _ctx.frequency,
        cents: _ctx.cents,
        noteName: _ctx.noteName,
        micRmsLevel: _ctx.currentMicRmsLevel,
        isRecording: _ctx.isRecording,
        isNoteHeld: _noteHold.isLocked,
      ),
      immediate: immediate,
    );
  }

  void emitTelemetryForTesting({required double frequency}) {
    _ctx.frequency = frequency;
    publishPitchTelemetry();
    updateTelemetry();
  }
}
