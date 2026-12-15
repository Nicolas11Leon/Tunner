import 'dart:math' as math;

import 'package:tunner/core/music_domain/note_entity.dart';
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../chord_analyzer/domain/chord_entity.dart';
import '../../../chord_analyzer/domain/polyphonic_pitch_entity.dart';
import '../../domain/i_pitch_detector_service.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable del análisis espectral, detección
/// polifónica de acordes, timbre H1-H8 asíncrono e ingesta del bus de señal.
class TunerChordSpectralController {
  final TunerVmContext _ctx;
  int _analysisGeneration = 0;

  TunerChordSpectralController(this._ctx);

  void toggleChordRecognition() {
    _ctx.isChordRecognitionActive = !_ctx.isChordRecognitionActive;
    _ctx.pitchService.setChordRecognitionEnabled(_ctx.isChordRecognitionActive);
    if (!_ctx.isChordRecognitionActive) {
      _analysisGeneration++;
      _ctx.recognizedChord = ChordEntity.none;
      _ctx.multiToneResult = PolyphonicMultiToneAnalysisResult.empty;
      _ctx.chordRecognizer.reset();
      _ctx.activeChromaVector = List<double>.filled(12, 0.0);
      _ctx.onPublishChordTelemetry?.call(immediate: true);
    }
    _ctx.notifyListeners();
  }

  void setChordRecognitionActive(bool active) {
    if (_ctx.isChordRecognitionActive != active) {
      toggleChordRecognition();
    }
  }

  void ingestBusAudioPcm(List<double> samples) {
    if (_ctx.isDisposed) return;
    double sumSquares = 0.0;
    for (final s in samples) {
      sumSquares += s * s;
    }
    _ctx.currentMicRmsLevel = samples.isNotEmpty
        ? math.sqrt(sumSquares / samples.length)
        : 0.0;
    _ctx.telemetryBus.publishRms(_ctx.currentMicRmsLevel);
    if (_ctx.isChordRecognitionActive) {
      processChordSamples(samples);
    } else {
      _ctx.latestAudioSamples = samples;
      _ctx.onPublishSpectrumTelemetry?.call(
        samples,
        sampleRateHz: _ctx.effectiveSampleRateHzValue,
        timbreAnalysis: _ctx.activeTimbreAnalysis,
      );
    }
    _ctx.onUpdateTelemetry?.call();
  }

  void ingestBusPitchFrame({
    required double frequencyHz,
    String noteName = '',
    double centsOffset = 0.0,
    double clarity = 0.95,
  }) {
    if (_ctx.isDisposed) return;
    if (frequencyHz <= 20.0) {
      _ctx.frequency = 0.0;
      _ctx.noteName = '--';
      _ctx.cents = 0.0;
      _ctx.vocalPedagogyController.resetOnSilence();
      _ctx.onPublishPitchTelemetry?.call();
      _ctx.onUpdateTelemetry?.call();
      return;
    }

    _ctx.frequency = frequencyHz;
    final resolvedNote = noteName.isNotEmpty
        ? noteName
        : NoteEntity.fromFrequency(
            frequencyHz,
            a4Ref: _ctx.referencePitch,
          ).name;
    _ctx.noteName = resolvedNote;
    _ctx.cents = centsOffset;
    if (clarity > 0.0) {
      _ctx.lastClarity = clarity.clamp(0.0, 1.0);
      _ctx.telemetryBus.publishClarity(_ctx.lastClarity);
    }

    final transcribedPkg = _ctx.scoreEditorController
        .processLiveTranscriptionFrame(
          activePackage: _ctx.activePackage,
          pitchHz: frequencyHz,
          clarity: _ctx.lastClarity > 0.0 ? _ctx.lastClarity : 0.95,
          noteName: resolvedNote,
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

    _ctx.vocalPedagogyController.processPitchFrame(
      pitchHz: frequencyHz,
      cents: _ctx.cents,
      noteName: resolvedNote,
    );

    _ctx.onPublishPitchTelemetry?.call();
    _ctx.onUpdateTelemetry?.call();
  }

  void ingestBusClockTick({required int tickIndex, required double bpm}) {
    if (_ctx.isDisposed) return;
    _ctx.bpm = bpm.round().clamp(20, 300);
    _ctx.scorePlaybackCoordinator.bpm = _ctx.bpm.toDouble();
    _ctx.currentSubTick = tickIndex;
    if (_ctx.activePackage.score.measures.isNotEmpty && !_ctx.isCountingIn) {
      _ctx.onUpdateExpectedNoteForTick?.call(tickIndex);
    }
    _ctx.notifyListeners();
  }

  void handleWorkerSpectralAnalysis(DspSpectralAnalysisFrame frame) {
    if (_ctx.isDisposed) return;
    _ctx.hasWorkerSpectralTelemetry = true;
    if (frame.sampleRate > 0) {
      _ctx.effectiveSampleRateHz = frame.sampleRate.toDouble();
    }
    if (frame.chromaVector != null) {
      _ctx.activeChromaVector = frame.chromaVector!;
    }
    if (frame.timbreAnalysis != null) {
      _ctx.activeTimbreAnalysis = frame.timbreAnalysis!;
      _ctx.timbreAsyncGeneration++;
    }

    if (_ctx.isChordRecognitionActive) {
      if (frame.polyphonicAnalysis != null) {
        _ctx.multiToneResult = frame.polyphonicAnalysis!;
      }
      final ChordEntity? detected = frame.recognizedChord;
      if (detected != null) {
        if (detected.isRecognized &&
            (_ctx.chordHistory.isEmpty || _ctx.chordHistory.last != detected)) {
          _ctx.chordHistory.add(detected);
          if (_ctx.chordHistory.length > 20) {
            _ctx.chordHistory.removeAt(0);
          }
        }
        _ctx.recognizedChord = detected;

        if (_ctx.scoreEditorController.isPolyphonicTranscriptionActive) {
          final poly = frame.polyphonicAnalysis;
          final noteNames = poly != null
              ? poly.voices.map((v) => v.fullNoteName).toList()
              : const <String>[];
          final effectiveNotes = noteNames.isNotEmpty
              ? noteNames
              : (detected.isRecognized ? detected.notes : <String>[]);
          final updatedPkg = _ctx.scoreEditorController
              .processPolyphonicTranscriptionFrame(
                activePackage: _ctx.activePackage,
                noteNames: effectiveNotes,
                energyRms: frame.rms,
              );
          if (updatedPkg != null) {
            _ctx.activePackage = updatedPkg;
          }
        }
      }
      _ctx.onPublishChordTelemetry?.call();
    }

    _ctx.onPublishSpectrumTelemetry?.call(
      _ctx.latestAudioSamples ?? const <double>[],
      sampleRateHz: _ctx.effectiveSampleRateHz,
      timbreAnalysis: _ctx.activeTimbreAnalysis,
    );
  }

  Future<void> ensureTimbreAnalysisAsync({double? fundamentalHz}) async {
    if (_ctx.isDisposed || _ctx.isComputingTimbreAsync) return;
    final double targetF0 = fundamentalHz ?? _ctx.frequency;
    final samples = _ctx.latestAudioSamples;
    if (targetF0 <= 20.0 || samples == null || samples.length < 64) return;
    if (_ctx.activeTimbreAnalysis.harmonics.isNotEmpty &&
        (_ctx.activeTimbreAnalysis.fundamentalHz - targetF0).abs() < 2.0) {
      return;
    }

    _ctx.isComputingTimbreAsync = true;
    final int gen = ++_ctx.timbreAsyncGeneration;
    final double sampleRate = _ctx.effectiveSampleRateHzValue;
    try {
      final maxH = _ctx.harmonicAnalyzer.maxHarmonics;
      final copiedSamples = List<double>.from(samples, growable: false);
      final result = await _ctx.heavyComputeRunner.run(
        () => HarmonicSeriesAnalyzer(maxHarmonics: maxH).analyze(
          fundamentalHz: targetF0,
          samples: copiedSamples,
          sampleRate: sampleRate,
        ),
      );
      if (_ctx.isDisposed || gen != _ctx.timbreAsyncGeneration) return;
      _ctx.activeTimbreAnalysis = result;
      _ctx.onPublishSpectrumTelemetry?.call(
        samples,
        sampleRateHz: sampleRate,
        timbreAnalysis: result,
      );
    } finally {
      if (gen == _ctx.timbreAsyncGeneration) {
        _ctx.isComputingTimbreAsync = false;
      }
    }
  }

  Future<void> processChordFileSamples(List<double> samples) async {
    if (_ctx.isDisposed || !_ctx.isChordRecognitionActive || samples.isEmpty) {
      return;
    }
    final generation = _analysisGeneration;
    final sampleRate = _ctx.effectiveSampleRateHzValue;
    final analysis = await _ctx.polyphonicWorker.analyzeFile(
      samples: samples,
      sampleRate: sampleRate,
      a4Ref: _ctx.referencePitch,
    );
    if (_ctx.isDisposed ||
        !_ctx.isChordRecognitionActive ||
        generation != _analysisGeneration) {
      return;
    }
    _ctx.latestAudioSamples = samples;
    _applyChordResult(samples, sampleRate, analysis.result, analysis.rms);
  }

  void processChordSamples(List<double> samples) {
    _ctx.latestAudioSamples = samples;
    if (!_ctx.isChordRecognitionActive) return;

    final sampleRate = _ctx.effectiveSampleRateHzValue;
    final generation = _analysisGeneration;
    _ctx.polyphonicWorker.submit(
      samples: samples,
      sampleRate: sampleRate,
      a4Ref: _ctx.referencePitch,
      onResult: (result, rms) {
        if (_ctx.isDisposed ||
            !_ctx.isChordRecognitionActive ||
            generation != _analysisGeneration) {
          return;
        }
        _applyChordResult(samples, sampleRate, result, rms);
      },
    );
  }

  void _applyChordResult(
    List<double> samples,
    double sampleRate,
    PolyphonicMultiToneAnalysisResult multiResult,
    double rms,
  ) {
    _ctx.multiToneResult = multiResult;
    _ctx.activeChromaVector = multiResult.chromaVector;

    final detected = multiResult.chord;
    if (detected.isRecognized) {
      if (_ctx.chordHistory.isEmpty || _ctx.chordHistory.last != detected) {
        _ctx.chordHistory.add(detected);
        if (_ctx.chordHistory.length > 20) {
          _ctx.chordHistory.removeAt(0);
        }
      }
    }
    _ctx.recognizedChord = detected;

    if (_ctx.scoreEditorController.isPolyphonicTranscriptionActive) {
      final noteNames = multiResult.voices.map((v) => v.fullNoteName).toList();
      final effectiveNotes = noteNames.isNotEmpty
          ? noteNames
          : (detected.isRecognized ? detected.notes : <String>[]);

      final updatedPkg = _ctx.scoreEditorController
          .processPolyphonicTranscriptionFrame(
            activePackage: _ctx.activePackage,
            noteNames: effectiveNotes,
            energyRms: rms,
          );
      if (updatedPkg != null) {
        _ctx.activePackage = updatedPkg;
      }
    }

    _ctx.onPublishChordTelemetry?.call();
    _ctx.onPublishSpectrumTelemetry?.call(
      samples,
      sampleRateHz: sampleRate,
      timbreAnalysis: _ctx.activeTimbreAnalysis,
    );
  }

  void updateChordFromPitch(double pitchHz) {
    if (pitchHz > 20.0) {
      final chroma = _ctx.chromaCalculator.calculateFromFrequencies(
        frequencyAmplitudes: {pitchHz: 1.0},
        a4Ref: _ctx.referencePitch,
      );
      _ctx.activeChromaVector = chroma;
      final detected = _ctx.chordRecognizer.identifyFromChroma(chroma);
      if (detected.isRecognized) {
        if (_ctx.chordHistory.isEmpty || _ctx.chordHistory.last != detected) {
          _ctx.chordHistory.add(detected);
          if (_ctx.chordHistory.length > 20) {
            _ctx.chordHistory.removeAt(0);
          }
        }
      }
      _ctx.recognizedChord = detected;
    } else {
      _ctx.recognizedChord = ChordEntity.none;
    }
  }

  void clearChordHistory() {
    _ctx.chordHistory.clear();
    _ctx.notifyListeners();
  }
}
