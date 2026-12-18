@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import '../../../core/audio/domain/i_native_audio_engine_port.dart';
import '../../../core/audio/domain/i_offline_audio_bounce_port.dart';
import '../../../core/audio/domain/canonical_wav_codec.dart';

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import '../../../core/audio/domain/audio_device_entity.dart';
import '../../../core/audio/domain/audio_engine_latency_metrics.dart';
import '../../../core/audio/domain/gain_ramp_preferences.dart';

part 'native_audio_ffi_symbols.dart';
part 'native_audio_ffi_types.dart';
part 'native_audio_engine_bindings.dart';
part 'native_audio_engine_controls.dart';
part 'native_audio_engine_pcm.dart';

class NativeFileTempoAnalysis {
  final double? bpm;
  final int durationFrames;
  final int sampleRate;
  final Float32List waveformSummary;

  const NativeFileTempoAnalysis({
    required this.bpm,
    required this.durationFrames,
    required this.sampleRate,
    required this.waveformSummary,
  });

  Duration get duration => Duration(
    microseconds:
        (durationFrames * Duration.microsecondsPerSecond) ~/ sampleRate,
  );
}

NativeFileTempoAnalysis? _analyzeNativeFileTempoPath(
  String filePath,
  String? customLibraryPath,
  bool detailedWaveform,
) {
  final analyze = customLibraryPath == null
      ? _nativeAnalyzeFileTempo
      : DynamicLibrary.open(
          customLibraryPath,
        ).lookupFunction<_AnalyzeFileTempoC, _AnalyzeFileTempoDart>(
          'tunner_engine_analyze_file_tempo',
        );
  final pathPtr = filePath.toNativeUtf8();
  final bpmPtr = calloc<Double>();
  final framesPtr = calloc<Uint64>();
  final sampleRatePtr = calloc<Uint32>();
  final waveformSamples = 96 * (detailedWaveform ? 16 : 1) * 3;
  final waveformPtr = calloc<Float>(waveformSamples);
  try {
    final result = analyze(
      pathPtr,
      bpmPtr,
      framesPtr,
      sampleRatePtr,
      waveformPtr,
      waveformSamples,
    );
    if (result < 0 || sampleRatePtr.value == 0) return null;
    return NativeFileTempoAnalysis(
      bpm: result == 1 ? bpmPtr.value : null,
      durationFrames: framesPtr.value,
      sampleRate: sampleRatePtr.value,
      waveformSummary: Float32List.fromList(
        waveformPtr.asTypedList(waveformSamples),
      ),
    );
  } finally {
    calloc.free(pathPtr);
    calloc.free(bpmPtr);
    calloc.free(framesPtr);
    calloc.free(sampleRatePtr);
    calloc.free(waveformPtr);
  }
}

/// Reads bounded key-analysis windows. Call from a background isolate.
Float32List? readNativeFileKeySamples(
  String filePath, {
  String? customLibraryPath,
}) {
  const capacity = 22050 * 3;
  final path = filePath.toNativeUtf8();
  final output = calloc<Float>(capacity);
  try {
    final read = customLibraryPath == null
        ? _nativeReadFileKeySamples
        : DynamicLibrary.open(
            customLibraryPath,
          ).lookupFunction<_ReadFileKeySamplesC, _ReadFileKeySamplesDart>(
            'tunner_engine_read_file_key_samples',
          );
    final count = read(path, output, capacity);
    return count > 0 && count <= capacity
        ? Float32List.fromList(output.asTypedList(count))
        : null;
  } on ArgumentError {
    return null;
  } finally {
    calloc.free(path);
    calloc.free(output);
  }
}

Future<NativeFileTempoAnalysis?> analyzeLocalFileTempoInBackground(
  String filePath, {
  String? customLibraryPath,
  bool detailedWaveform = false,
}) => Isolate.run(
  () => _analyzeNativeFileTempoPath(
    filePath,
    customLibraryPath,
    detailedWaveform,
  ),
);

/// Capacidades estaticas sincronizadas con `native/engine/tunner_audio_engine.h`.
const int kTunnerEngineMaxTracks = 16;
const int kTunnerEngineMaxBuses = 4;

/// Tipos de fuente de pista sincronizados con `TunnerSourceType`.
abstract final class TunnerSourceType {
  static const int none = 0;
  static const int sine = 1;
  static const int pcmRing = 2;
  static const int captureInput = 3;
  static const int callback = 4;
  static const int metronome = 5;
  static const int sequencer = 6;
  static const int deckBuffer = 7;
  static const int synthPoly = 8;
  static const int pcmClips = 9;
  static const int droneClip = 10;
  static const int timelineClip = 11;
}

/// Values kept in sync with `TunnerFileStreamState` in the native C header.
abstract final class NativeFileStreamState {
  static const int idle = 0;
  static const int running = 1;
  static const int eof = 2;
  static const int error = 3;
  static const int stopped = 4;
}

/// Categorias de clips PCM en memoria compartida sincronizadas con `TunnerClipCategory`.
abstract final class TunnerClipCategory {
  static const int sfxNote = 0;
  static const int drone = 1;
  static const int timeline = 2;
  static const int channel = 3;
}

/// Codigos de comando para la cola SPSC lock-free Dart -> C.
abstract final class TunnerEngineCommandType {
  static const int nop = 0;
  static const int setTrackGainDb = 1;
  static const int setTrackPan = 2;
  static const int setTrackMute = 3;
  static const int setTrackSolo = 4;
  static const int setTrackRouteBus = 5;
  static const int setTrackSendDb = 6;
  static const int setTrackSourceSine = 7;
  static const int setBusGainDb = 8;
  static const int setBusPan = 9;
  static const int setBusMute = 10;
  static const int setBusSolo = 11;
  static const int setMasterGainDb = 12;
  static const int setMasterMute = 13;
  static const int setMasterLimiter = 14;
  static const int setTrackEqBand = 15;
  static const int setTrackEqBypass = 16;
  static const int setTrackFilter = 17;
  static const int setTrackDelay = 18;
  static const int setTrackTimePitch = 19;
  static const int setTrackLoop = 20;
  static const int setBusReverb = 21;
  static const int setBusReverbMix = 22;
  static const int triggerNote = 23;
  static const int stopPolyNotes = 24;
  static const int setTrackPaused = 25;
  static const int setMasterEqBand = 26;
  static const int setMasterEqBypass = 27;
  static const int setMasterCompThreshold = 28;
  static const int setMasterCompRatio = 29;
  static const int setMasterCompBypass = 30;
  static const int setMasterMono = 31;
  static const int setGainRampMs = 32;
  static const int setTrackBinauralPanner = 34;
  static const int setTrackSidechainRoute = 35;
  static const int setTrackSidechainDynamics = 36;
  static const int setTrackSidechainTimes = 37;
  static const int setMasterLimiterMultiband = 38;
  static const int setTrackBeatFx = 39;
  static const int setTrackBeatFxTiming = 40;
}

/// Ranges mirrored from the documented C11 sidechain contract.
///
/// Attack/release coefficients use `exp(-1 / (tauSeconds * sampleRate))`;
/// threshold and ratio ranges are validated again when C drains each command.
abstract final class TunnerSidechainControlRange {
  static const double minThresholdDb = -60.0;
  static const double maxThresholdDb = 0.0;
  static const double minRatio = 1.0;
  static const double maxRatio = 20.0;
  static const double minAttackMs = 0.1;
  static const double maxAttackMs = 100.0;
  static const double minReleaseMs = 10.0;
  static const double maxReleaseMs = 2000.0;
}

/// Representacion ABI de `TunnerEngineMeters` en memoria compartida C -> Dart.
final class TunnerEngineMetersStruct extends Struct {
  @Uint64()
  external int sequence;

  @Uint64()
  external int processedFrames;

  @Uint64()
  external int callbackCount;

  @Uint64()
  external int commandQueueDropped;

  @Uint64()
  external int captureOverruns;

  @Float()
  external double masterPeakL;

  @Float()
  external double masterPeakR;

  @Float()
  external double masterRmsL;

  @Float()
  external double masterRmsR;

  @Float()
  external double masterPeakDbL;

  @Float()
  external double masterPeakDbR;

  @Float()
  external double limiterGainReductionDb;

  @Float()
  external double reservedF;

  @Array(16)
  external Array<Float> trackPeak;

  @Array(4)
  external Array<Float> busPeak;
}

/// ABI de `TunnerEngineLatencyInfo`; todos los campos son enteros de 32 bits.
final class TunnerEngineLatencyInfoStruct extends Struct {
  @Uint32()
  external int configuredSampleRate;

  @Uint32()
  external int configuredBlockFrames;

  @Uint32()
  external int playbackSampleRate;

  @Uint32()
  external int playbackPeriodFrames;

  @Uint32()
  external int playbackAvailable;
}

/// Instantanea inmutable de medidores del motor nativo leida sin locks.
class TunnerEngineMetersSnapshot {
  final int sequence;
  final int processedFrames;
  final int callbackCount;
  final int commandQueueDropped;
  final int captureOverruns;
  final double masterPeakL;
  final double masterPeakR;
  final double masterRmsL;
  final double masterRmsR;
  final double masterPeakDbL;
  final double masterPeakDbR;
  final double limiterGainReductionDb;
  final List<double> trackPeaks;
  final List<double> busPeaks;

  const TunnerEngineMetersSnapshot({
    required this.sequence,
    required this.processedFrames,
    required this.callbackCount,
    required this.commandQueueDropped,
    required this.captureOverruns,
    required this.masterPeakL,
    required this.masterPeakR,
    required this.masterRmsL,
    required this.masterRmsR,
    required this.masterPeakDbL,
    required this.masterPeakDbR,
    required this.limiterGainReductionDb,
    required this.trackPeaks,
    required this.busPeaks,
  });

  factory TunnerEngineMetersSnapshot.fromStruct(TunnerEngineMetersStruct s) {
    return TunnerEngineMetersSnapshot(
      sequence: s.sequence,
      processedFrames: s.processedFrames,
      callbackCount: s.callbackCount,
      commandQueueDropped: s.commandQueueDropped,
      captureOverruns: s.captureOverruns,
      masterPeakL: s.masterPeakL,
      masterPeakR: s.masterPeakR,
      masterRmsL: s.masterRmsL,
      masterRmsR: s.masterRmsR,
      masterPeakDbL: s.masterPeakDbL,
      masterPeakDbR: s.masterPeakDbR,
      limiterGainReductionDb: s.limiterGainReductionDb,
      trackPeaks: List<double>.generate(
        kTunnerEngineMaxTracks,
        (i) => s.trackPeak[i],
        growable: false,
      ),
      busPeaks: List<double>.generate(
        kTunnerEngineMaxBuses,
        (i) => s.busPeak[i],
        growable: false,
      ),
    );
  }
}

/// Resultado de decodificacion de audio estéreo in-process (WAV, MP3, FLAC, OGG) via miniaudio.
class DecodedAudioResult {
  final Float32List left;
  final Float32List right;
  final int sampleRate;
  final int channels;

  const DecodedAudioResult({
    required this.left,
    required this.right,
    required this.sampleRate,
    required this.channels,
  });

  int get frameCount => left.length;
}

/// Wrapper FFI del motor nativo de audio en tiempo real (`libtunner_audio_engine`).
/// Administra la vida util del grafo pull en C11, cola SPSC Dart -> C y lectura de medidores
/// en memoria compartida sin asignaciones en el callback.
class NativeAudioEngineFfi extends _NativeEngineBindings
    with _NativeEnginePcm, _NativeEngineControls {
  static const int trackSequencer = 0;
  static const int trackMetronome = 1;
  static const int trackSynthPoly = 2;
  static const int trackDiapason = 3;
  static const int trackPcmClips = 4;
  static const int trackDrone = 5;
  static const int trackTimeline = 6;
  static const int trackPracticeTake = 9;

  NativeAudioEngineFfi({
    super.sampleRate,
    super.blockSize,
    super.masterLimiterEnabled,
    super.masterLimiterThresholdDb,
    super.masterLimiterReleaseMs,
    super.masterLimiterMultibandEnabled,
    super.customLibraryPath,
  });

  @override
  int setChannelBinauralPanner(
    String channelId, {
    required bool enabled,
    required double azimuthDegrees,
    double rampMs = 5.0,
  }) {
    final trackIndex = switch (channelId) {
      'instrument_note' => trackPcmClips,
      'practice_take' => trackPracticeTake,
      _ => -1,
    };
    if (trackIndex < 0) return -1;
    return setTrackBinauralPanner(
      trackIndex,
      enabled: enabled,
      azimuthDegrees: azimuthDegrees,
      rampMs: rampMs,
    );
  }

  /// Dispara una nota polifonica armonica en la pista [trackSynthPoly].
  int triggerNoteTone({
    required double frequencyHz,
    required int durationMs,
    double gain = 0.8,
  }) {
    if (!isNativeAvailable) return -1;
    setTrackSourceType(trackSynthPoly, TunnerSourceType.synthPoly);
    return _triggerNoteFn(
      _res.enginePtr,
      frequencyHz,
      durationMs.clamp(20, 60000),
      gain.clamp(0.0, 1.0),
    );
  }

  int stopPolyNotes() {
    if (!isNativeAvailable) return -1;
    return _stopPolyNotesFn(_res.enginePtr);
  }

  /// Carga y reproduce en memoria RAM un buffer PCM en un slot nativo libre.
  int playPcmClip({
    required Float32List left,
    Float32List? right,
    required int sourceSampleRate,
    double gain = 0.8,
    bool loop = false,
    int category = TunnerClipCategory.sfxNote,
    int trackIndex = trackPcmClips,
    double playbackRate = 1.0,
  }) {
    if (!isNativeAvailable ||
        left.isEmpty ||
        sourceSampleRate <= 0 ||
        trackIndex < 0 ||
        trackIndex >= maxTracks) {
      return -1;
    }
    final frames = right != null && right.length < left.length
        ? right.length
        : left.length;
    if (frames <= 0) return -1;

    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    ptrL.asTypedList(frames).setRange(0, frames, left);
    ptrR.asTypedList(frames).setRange(0, frames, right ?? left);

    return _playPcmClipFn(
      _res.enginePtr,
      trackIndex,
      category,
      ptrL,
      ptrR,
      frames,
      sourceSampleRate,
      loop ? 1 : 0,
      gain.clamp(0.0, 2.0),
      playbackRate.clamp(0.25, 4.0),
    );
  }

  int stopClipSlot(int slotId) {
    if (!isNativeAvailable || slotId < 0) return -1;
    return _stopClipSlotFn(_res.enginePtr, slotId);
  }

  int stopClipsByCategory(int category) {
    if (!isNativeAvailable || category < 0) return -1;
    return _stopClipsByCategoryFn(_res.enginePtr, category);
  }

  int stopAllClips() {
    if (!isNativeAvailable) return -1;
    return _stopAllClipsFn(_res.enginePtr);
  }

  int pauseClipSlot(int slotId, bool paused) {
    if (!isNativeAvailable || slotId < 0) return -1;
    return _pauseClipSlotFn(_res.enginePtr, slotId, paused ? 1 : 0);
  }

  int setClipGain(int slotId, double gain) {
    if (!isNativeAvailable || slotId < 0) return -1;
    return _setClipGainFn(_res.enginePtr, slotId, gain.clamp(0.0, 2.0));
  }

  int setClipPlaybackRate(int slotId, double rate) {
    if (!isNativeAvailable || slotId < 0) return -1;
    return _setClipPlaybackRateFn(
      _res.enginePtr,
      slotId,
      rate.clamp(0.25, 4.0),
    );
  }

  int seekClipSlot(int slotId, int framePosition) {
    if (!isNativeAvailable || slotId < 0 || framePosition < 0) return -1;
    return _seekClipSlotFn(_res.enginePtr, slotId, framePosition);
  }

  bool isClipSlotActive(int slotId) {
    if (!isNativeAvailable || slotId < 0) return false;
    return _isClipSlotActiveFn(_res.enginePtr, slotId) == 1;
  }

  int getActiveClipCount() {
    if (!isNativeAvailable) return 0;
    return _getActiveClipCountFn(_res.enginePtr);
  }

  int getActiveSynthVoiceCount() {
    if (!isNativeAvailable) return 0;
    return _getActiveSynthVoiceCountFn(_res.enginePtr);
  }

  double getClipPlayhead(int slotId) {
    if (!isNativeAvailable || slotId < 0) return 0.0;
    return _getClipPlayheadFn(_res.enginePtr, slotId);
  }

  int getClipState(int slotId) {
    if (!isNativeAvailable || slotId < 0) return 0;
    return _getClipStateFn(_res.enginePtr, slotId);
  }

  int startDuplex() {
    if (!isNativeAvailable) return -1;
    return _startDuplexFn(_res.enginePtr);
  }

  /// Opens only the selected playback endpoint; microphone capture stays closed.
  int startPlayback() {
    if (!isNativeAvailable) return -1;
    return _startPlaybackFn(_res.enginePtr);
  }

  void stopDuplex() {
    if (!isNativeAvailable) return;
    _stopDuplexFn(_res.enginePtr);
  }
}
