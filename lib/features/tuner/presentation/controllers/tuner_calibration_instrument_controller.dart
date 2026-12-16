import 'dart:async';
import 'dart:typed_data';

import 'package:tunner/core/music_domain/note_entity.dart';
import '../../../../core/domain/theory/theory.dart' as theory;
import '../../../acoustic_lab/domain/harmonic_series_analyzer.dart';
import '../../../drone/domain/harmonic_drone_config.dart';
import '../../../instrument/domain/instrument_profile_entity.dart';
import '../../../instrument/domain/smart_instrument_detector.dart';
import '../../domain/acoustic_rigor_profile.dart';
import '../../domain/instrument_acoustic_filter.dart';
import 'tuner_vm_context.dart';

/// Controlador cohesivo responsable de la calibración de micrófono,
/// perfiles de instrumento y rigor acústico, diapasón, dron armónico,
/// SoundFont SF2 y consola mezcladora.
class TunerCalibrationInstrumentController {
  final TunerVmContext _ctx;

  TunerCalibrationInstrumentController(this._ctx);

  void selectSoundFontPatch(int patch) {
    _ctx.soundFontSynthesizer.selectPatch(patch);
    _ctx.notifyListeners();
  }

  Uint8List synthesizeSoundFontNote({
    required int midiPitch,
    double durationSeconds = 1.0,
    int velocity = 100,
  }) {
    final wavBytes = _ctx.soundFontSynthesizer.synthesizeNoteWav(
      midiPitch: midiPitch,
      durationSeconds: durationSeconds,
      velocity: velocity,
    );
    if (wavBytes.isNotEmpty) {
      unawaited(_ctx.audioSynthesizer.playPcmWav(wavBytes));
    }
    return wavBytes;
  }

  void setMicrophoneGain(double gain) {
    _ctx.micProfile = _ctx.micProfile.copyWith(
      digitalGain: gain.clamp(0.2, 5.0),
    );
    _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void setNoiseGateThreshold(double threshold) {
    _ctx.micProfile = _ctx.micProfile.copyWith(
      noiseGateThreshold: threshold.clamp(0.001, 0.100),
    );
    _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleDcBlocker(bool enabled) {
    _ctx.micProfile = _ctx.micProfile.copyWith(enableDcBlocker: enabled);
    _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  Future<void> refreshAudioDevices() async {
    _ctx.availableAudioDevices = await _ctx.pitchService.listInputDevices();
    _ctx.notifyListeners();
  }

  Future<void> selectAudioDevice(String deviceId) async {
    await _ctx.pitchService.setInputDevice(deviceId);
    _ctx.micProfile = _ctx.micProfile.copyWith(deviceId: deviceId);
    _ctx.notifyListeners();
    await _ctx.triggerAutoSave();
  }

  Future<void> calibrateAmbientNoiseFloor({
    Duration calibrationDuration = const Duration(milliseconds: 1600),
  }) async {
    if (_ctx.isCalibratingNoiseFloor || _ctx.isDisposed) return;
    _ctx.isCalibratingNoiseFloor = true;
    _ctx.notifyListeners();

    try {
      final outcome = await _ctx.calibrationAndDroneHelper
          .calibrateAmbientNoiseFloor(
            pitchService: _ctx.pitchService,
            wasRecording: _ctx.isRecording,
            isDisposed: () => _ctx.isDisposed,
            latestSamplesProvider: () => _ctx.latestAudioSamples,
            calibrationDuration: calibrationDuration,
          );

      if (_ctx.isDisposed || outcome == null) return;

      _ctx.lastNoiseReport = outcome.report;
      _ctx.micProfile = _ctx.micProfile.copyWith(
        noiseGateThreshold: outcome.recommendedNoiseGate,
        measuredNoiseFloorRms: outcome.measuredNoiseFloorRms,
      );
      _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    } finally {
      _ctx.isCalibratingNoiseFloor = false;
      if (!_ctx.isDisposed) {
        _ctx.notifyListeners();
      }
    }

    if (_ctx.isDisposed) return;
    await _ctx.triggerAutoSave();
  }

  void setInstrumentProfile(InstrumentProfileEntity instrument) {
    _ctx.activeInstrument = instrument;
    syncInstrumentAcousticFilter();
    _ctx.onValidatePerformance?.call();

    _ctx.vocalPedagogyController.adaptActiveLessonToInstrument(
      _ctx.activeInstrument,
      toleranceCents: _ctx.centsTolerance,
    );

    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleSmartInstrumentTuning() {
    _ctx.isSmartInstrumentTuningActive = !_ctx.isSmartInstrumentTuningActive;
    if (!_ctx.isSmartInstrumentTuningActive) {
      _ctx.lastDetectedMatch = null;
    }
    _ctx.notifyListeners();
  }

  void toggleAutoSwitchInstrument() {
    _ctx.autoSwitchInstrumentEnabled = !_ctx.autoSwitchInstrumentEnabled;
    _ctx.notifyListeners();
  }

  void applyDetectedInstrumentMatch(SmartInstrumentMatch match) {
    setInstrumentProfile(match.instrument);
    selectSoundFontPatch(match.soundFontPatch);
    _ctx.lastDetectedMatch = match;
    _ctx.notifyListeners();
  }

  void dismissSmartInstrumentMatch() {
    _ctx.lastDetectedMatch = null;
    _ctx.notifyListeners();
  }

  SmartInstrumentMatch? evaluateSmartInstrumentAcoustics({
    required double freqHz,
    required List<double> overtones,
    required double clarity,
    required double centroidHz,
    double minimumConfidence = 0.75,
  }) {
    if (freqHz <= 0 || clarity < 0.60) return null;

    final signature = AcousticSignature(
      fundamentalFrequencyHz: freqHz,
      clarity: clarity,
      overtoneAmplitudes: overtones,
      spectralCentroidHz: centroidHz,
    );

    final match = _ctx.smartInstrumentDetector.bestMatch(
      signature,
      minimumConfidence: minimumConfidence,
    );

    final previousMatchId = _ctx.lastDetectedMatch?.instrument.id;
    if (match != null) {
      _ctx.lastDetectedMatch = match;
      if (_ctx.autoSwitchInstrumentEnabled &&
          match.instrument.id != _ctx.activeInstrument.id) {
        applyDetectedInstrumentMatch(match);
      } else if (previousMatchId != match.instrument.id) {
        _ctx.notifyListeners();
      }
    }

    return match;
  }

  void evaluateSmartInstrumentFromPitch(double pitch) {
    if (pitch <= 20.0) return;
    final TimbreAnalysisResult timbre =
        (_ctx.activeTimbreAnalysis.harmonics.isNotEmpty &&
            (_ctx.activeTimbreAnalysis.fundamentalHz - pitch).abs() < 2.0)
        ? _ctx.activeTimbreAnalysis
        : _ctx.harmonicAnalyzer.analyze(
            fundamentalHz: pitch,
            samples: _ctx.latestAudioSamples,
            sampleRate: _ctx.effectiveSampleRateHzValue,
          );
    if (timbre.harmonics.isEmpty) return;
    evaluateSmartInstrumentAcoustics(
      freqHz: pitch,
      overtones: timbre.harmonics
          .map((h) => h.relativeAmplitude)
          .toList(growable: false),
      clarity: _ctx.lastClarity > 0.0 ? _ctx.lastClarity.clamp(0.0, 1.0) : 0.85,
      centroidHz: timbre.spectralCentroidHz > 0
          ? timbre.spectralCentroidHz
          : pitch,
      minimumConfidence: 0.65,
    );
  }

  void toggleInstrumentIsolation() {
    _ctx.isInstrumentIsolationActive = !_ctx.isInstrumentIsolationActive;
    _ctx.acousticRigorProfile = _ctx.acousticRigorProfile.copyWith(
      enableInstrumentIsolation: _ctx.isInstrumentIsolationActive,
    );
    syncInstrumentAcousticFilter();
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void setInstrumentIsolation(bool active) {
    if (_ctx.isInstrumentIsolationActive != active) {
      _ctx.isInstrumentIsolationActive = active;
      _ctx.acousticRigorProfile = _ctx.acousticRigorProfile.copyWith(
        enableInstrumentIsolation: active,
      );
      syncInstrumentAcousticFilter();
      _ctx.notifyListeners();
      unawaited(_ctx.triggerAutoSave());
    }
  }

  void setAcousticRigorPreset(AcousticRigorPreset preset) {
    final baseGate = _ctx.micProfile.measuredNoiseFloorRms > 0.0001
        ? _ctx.micProfile.measuredNoiseFloorRms * 2.2
        : _ctx.micProfile.noiseGateThreshold;
    _ctx.acousticRigorProfile = AcousticRigorProfile.fromPreset(
      preset,
      isAdvancedMode: _ctx.acousticRigorProfile.isAdvancedMode,
      baseNoiseGate: baseGate,
      baseGain: _ctx.micProfile.digitalGain,
    ).copyWith(pitchSmoothingMs: _ctx.acousticRigorProfile.pitchSmoothingMs);
    _ctx.micProfile = _ctx.micProfile.copyWith(
      noiseGateThreshold: _ctx.acousticRigorProfile.noiseGateThreshold,
      digitalGain: _ctx.acousticRigorProfile.digitalGain,
      enableDcBlocker: _ctx.acousticRigorProfile.enableDcBlocker,
    );
    _ctx.isInstrumentIsolationActive =
        _ctx.acousticRigorProfile.enableInstrumentIsolation;
    _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    syncInstrumentAcousticFilter();
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void setAcousticRigorAdvancedParameters({
    double? pitchSmoothingMs,
    double? minClarity,
    int? minConsecutiveFrames,
    double? maxCentsDeviation,
    double? noiseGateThreshold,
    double? digitalGain,
    bool? enableDcBlocker,
    bool? enableInstrumentIsolation,
  }) {
    _ctx.acousticRigorProfile = _ctx.acousticRigorProfile.copyWith(
      preset: AcousticRigorPreset.custom,
      pitchSmoothingMs: pitchSmoothingMs,
      minClarity: minClarity,
      minConsecutiveFrames: minConsecutiveFrames,
      maxCentsDeviation: maxCentsDeviation,
      noiseGateThreshold: noiseGateThreshold,
      digitalGain: digitalGain,
      enableDcBlocker: enableDcBlocker,
      enableInstrumentIsolation: enableInstrumentIsolation,
    );
    _ctx.micProfile = _ctx.micProfile.copyWith(
      noiseGateThreshold: _ctx.acousticRigorProfile.noiseGateThreshold,
      digitalGain: _ctx.acousticRigorProfile.digitalGain,
      enableDcBlocker: _ctx.acousticRigorProfile.enableDcBlocker,
    );
    if (enableInstrumentIsolation != null) {
      _ctx.isInstrumentIsolationActive = enableInstrumentIsolation;
    }
    _ctx.pitchService.updateCalibrationProfile(_ctx.micProfile);
    syncInstrumentAcousticFilter();
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleAcousticRigorAdvancedView() {
    _ctx.acousticRigorProfile = _ctx.acousticRigorProfile.copyWith(
      isAdvancedMode: !_ctx.acousticRigorProfile.isAdvancedMode,
    );
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void syncInstrumentAcousticFilter() {
    final isolationActive =
        _ctx.isInstrumentIsolationActive &&
        _ctx.acousticRigorProfile.enableInstrumentIsolation;
    if (!isolationActive || _ctx.activeInstrument.id == 'voice') {
      _ctx.pitchService.setInstrumentAcousticFilter(
        InstrumentAcousticFilterConfig.universal(
          enabled: isolationActive,
          adaptiveWindowMinFrequencyHz:
              isolationActive && _ctx.activeInstrument.id == 'voice'
              ? _ctx.activeInstrument.minFrequencyHz
              : null,
        ).copyWith(
          pitchSmoothingMs: _ctx.acousticRigorProfile.pitchSmoothingMs,
          minClarity: _ctx.acousticRigorProfile.minClarity,
          minConsecutiveFrames: _ctx.acousticRigorProfile.minConsecutiveFrames,
          maxCentsDeviation: _ctx.acousticRigorProfile.maxCentsDeviation,
        ),
      );
    } else {
      _ctx.pitchService.setInstrumentAcousticFilter(
        InstrumentAcousticFilterConfig.forInstrument(
          minFrequencyHz: _ctx.activeInstrument.minFrequencyHz,
          maxFrequencyHz: _ctx.activeInstrument.maxFrequencyHz,
          enabled: true,
          minClarity: _ctx.acousticRigorProfile.minClarity,
        ).copyWith(
          pitchSmoothingMs: _ctx.acousticRigorProfile.pitchSmoothingMs,
          minConsecutiveFrames: _ctx.acousticRigorProfile.minConsecutiveFrames,
          maxCentsDeviation: _ctx.acousticRigorProfile.maxCentsDeviation,
        ),
      );
    }
  }

  Future<void> toggleDiapasonTone() async {
    if (_ctx.audioSynthesizer.isDiapasonPlaying) {
      await _ctx.audioSynthesizer.stopDiapasonTone();
    } else {
      await _ctx.audioSynthesizer.startDiapasonTone(_ctx.referencePitch);
    }
    _ctx.notifyListeners();
  }

  Future<void> stopDiapasonTone() async {
    if (_ctx.audioSynthesizer.isDiapasonPlaying) {
      await _ctx.audioSynthesizer.stopDiapasonTone();
      _ctx.notifyListeners();
    }
  }

  Future<void> playSyntheticTone(
    double frequencyHz, {
    Duration duration = const Duration(milliseconds: 600),
  }) async {
    await _ctx.audioSynthesizer.playNoteTone(
      frequency: frequencyHz,
      duration: duration,
    );
  }

  Future<void> startReferencePitchTone(double frequencyHz) async {
    await _ctx.audioSynthesizer.startDiapasonTone(frequencyHz);
    _ctx.notifyListeners();
  }

  Future<void> playMidiNoteTone(int midiNote) async {
    final freqHz = theory.PitchConverter.midiToFrequency(
      midiNote,
      a4: _ctx.referencePitch,
    );
    await _ctx.audioSynthesizer.startDiapasonTone(freqHz);
  }

  Future<void> stopReferenceTone() async {
    await stopDiapasonTone();
  }

  Future<void> setDroneConfig(HarmonicDroneConfig config) async {
    _ctx.droneConfig = config;
    if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
      await refreshDronePlayback();
    }
    _ctx.notifyListeners();
  }

  Future<void> toggleDrone() async {
    if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
      await _ctx.audioSynthesizer.stopDroneLoop();
    } else {
      await refreshDronePlayback();
    }
    _ctx.notifyListeners();
  }

  Future<void> stopDrone() async {
    if (_ctx.audioSynthesizer.isDroneLoopPlaying) {
      await _ctx.audioSynthesizer.stopDroneLoop();
      _ctx.notifyListeners();
    }
  }

  Future<void> refreshDronePlayback() async {
    await _ctx.calibrationAndDroneHelper.refreshDronePlayback(
      droneSynthesizer: _ctx.droneSynthesizer,
      audioSynthesizer: _ctx.audioSynthesizer,
      config: _ctx.droneConfig,
      a4Ref: _ctx.referencePitch,
      temperament: _ctx.selectedTemperament,
      temperamentRootKey: _ctx.temperamentRootKey,
    );
  }

  void setTrackVolume(String trackId, double volume) {
    _ctx.mixerConsole = _ctx.mixerConsole.copyWithTrackVolume(trackId, volume);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleTrackMute(String trackId) {
    _ctx.mixerConsole = _ctx.mixerConsole.toggleMute(trackId);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void toggleTrackSolo(String trackId) {
    _ctx.mixerConsole = _ctx.mixerConsole.toggleSolo(trackId);
    _ctx.notifyListeners();
    unawaited(_ctx.triggerAutoSave());
  }

  void playReferenceTone([String noteName = 'La4']) {
    if (_ctx.audioSynthesizer.isDiapasonPlaying) {
      unawaited(_ctx.audioSynthesizer.stopDiapasonTone());
      _ctx.notifyListeners();
      return;
    }
    final double freq = NoteEntity.frequencyForNote(
      noteName,
      a4Ref: _ctx.referencePitch,
    );
    if (freq > 0) {
      unawaited(_ctx.audioSynthesizer.startDiapasonTone(freq));
      _ctx.notifyListeners();
    }
  }
}
