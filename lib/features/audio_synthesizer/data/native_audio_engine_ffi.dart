@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import '../../../core/audio/domain/i_native_audio_engine_port.dart';

import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import '../../../core/audio/domain/audio_device_entity.dart';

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

@Native<Pointer<Void> Function(Uint32, Uint32)>(symbol: 'tunner_engine_create')
external Pointer<Void> _nativeCreate(int sampleRate, int blockSize);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_engine_destroy')
external void _nativeDestroy(Pointer<Void> engine);

@Native<Int32 Function()>(symbol: 'tunner_engine_has_miniaudio')
external int _nativeHasMiniaudio();

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_start_duplex')
external int _nativeStartDuplex(Pointer<Void> engine);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_duplex')
external void _nativeStopDuplex(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_is_running')
external int _nativeIsRunning(Pointer<Void> engine);

@Native<
  Int32 Function(Pointer<Void>, Uint32, Uint32, Uint32, Uint32, Float, Float)
>(symbol: 'tunner_engine_enqueue_scalar')
external int _nativeEnqueueScalar(
  Pointer<Void> engine,
  int type,
  int targetId,
  int auxId,
  int valueU1,
  double valueF1,
  double valueF2,
);

@Native<
  Int32 Function(Pointer<Void>, Uint32, Pointer<Float>, Pointer<Float>, Uint32)
>(symbol: 'tunner_engine_write_track_pcm')
external int _nativeWriteTrackPcm(
  Pointer<Void> engine,
  int trackIndex,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_read_capture_pcm',
)
external int _nativeReadCapturePcm(
  Pointer<Void> engine,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int maxFrames,
);

@Native<Int32 Function(Pointer<Void>, Int32)>(
  symbol: 'tunner_engine_set_master_capture_enabled',
)
external int _nativeSetMasterCaptureEnabled(Pointer<Void> engine, int enabled);

@Native<Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_read_master_pcm',
)
external int _nativeReadMasterPcm(
  Pointer<Void> engine,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int maxFrames,
);

@Native<Void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32)>(
  symbol: 'tunner_engine_render_block',
)
external void _nativeRenderBlock(
  Pointer<Void> engine,
  Pointer<Float> captureIn,
  Pointer<Float> stereoOut,
  int frameCount,
);

@Native<
  Int32 Function(
    Pointer<Void>,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Pointer<Float>,
    Uint32,
  )
>(symbol: 'tunner_engine_render_block_planar')
external int _nativeRenderBlockPlanar(
  Pointer<Void> engine,
  Pointer<Float> capLeft,
  Pointer<Float> capRight,
  Pointer<Float> outLeft,
  Pointer<Float> outRight,
  int frameCount,
);

@Native<Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_meters_ptr',
)
external Pointer<TunnerEngineMetersStruct> _nativeGetMetersPtr(
  Pointer<Void> engine,
);

@Native<Int32 Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>)>(
  symbol: 'tunner_engine_read_meters',
)
external int _nativeReadMeters(
  Pointer<Void> engine,
  Pointer<TunnerEngineMetersStruct> outMeters,
);

@Native<Uint32 Function()>(symbol: 'tunner_engine_get_command_queue_capacity')
external int _nativeGetCommandQueueCapacity();

@Native<Uint32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_lookahead_samples',
)
external int _nativeGetLookaheadSamples(Pointer<Void> engine);

@Native<Pointer<Void> Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_sequencer',
)
external Pointer<Void> _nativeGetSequencer(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_set_track_source_type',
)
external int _nativeSetTrackSourceType(
  Pointer<Void> engine,
  int trackIndex,
  int sourceType,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_track_loop',
)
external int _nativeGetTrackLoop(Pointer<Void> engine, int trackIndex);

@Native<Int32 Function(Pointer<Void>, Float, Uint32, Float)>(
  symbol: 'tunner_engine_trigger_note',
)
external int _nativeTriggerNote(
  Pointer<Void> engine,
  double frequencyHz,
  int durationMs,
  double gain,
);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_poly_notes')
external int _nativeStopPolyNotes(Pointer<Void> engine);

@Native<
  Int32 Function(
    Pointer<Void>,
    Uint32,
    Pointer<Float>,
    Pointer<Float>,
    Uint32,
    Uint32,
  )
>(symbol: 'tunner_engine_load_track_buffer')
external int _nativeLoadTrackBuffer(
  Pointer<Void> engine,
  int trackIndex,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
  int loopEnabled,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_seek_track',
)
external int _nativeSeekTrack(
  Pointer<Void> engine,
  int trackIndex,
  int framePos,
);

@Native<
  Uint32 Function(Pointer<Float>, Uint32, Pointer<Float>, Uint32, Double)
>(symbol: 'tunner_sinc_resample_mono')
external int _nativeSincResampleMono(
  Pointer<Float> inSamples,
  int inFrames,
  Pointer<Float> outSamples,
  int maxOutFrames,
  double rateRatio,
);

@Native<
  Uint32 Function(
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
    Double,
    Uint32,
  )
>(symbol: 'tunner_wsola_stretch_mono')
external int _nativeWsolaStretchMono(
  Pointer<Float> inSamples,
  int inFrames,
  Pointer<Float> outSamples,
  int maxOutFrames,
  double tempoRatio,
  int sampleRate,
);

@Native<Uint32 Function()>(symbol: 'tunner_freeverb_get_comb_count')
external int _nativeFreeverbCombCount();

@Native<Uint32 Function()>(symbol: 'tunner_freeverb_get_allpass_count')
external int _nativeFreeverbAllpassCount();

@Native<
  Uint32 Function(
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
    Pointer<Float>,
    Uint32,
  )
>(symbol: 'tunner_fft_convolve_mono')
external int _nativeFftConvolveMono(
  Pointer<Float> signal,
  int signalLen,
  Pointer<Float> ir,
  int irLen,
  Pointer<Float> outSamples,
  int maxOutLen,
);

@Native<
  Int32 Function(
    Pointer<Void>,
    Uint32,
    Uint32,
    Pointer<Float>,
    Pointer<Float>,
    Uint32,
    Uint32,
    Uint32,
    Float,
    Float,
  )
>(symbol: 'tunner_engine_play_pcm_clip')
external int _nativePlayPcmClip(
  Pointer<Void> engine,
  int trackIndex,
  int category,
  Pointer<Float> left,
  Pointer<Float> right,
  int frameCount,
  int sourceSampleRate,
  int loop,
  double gain,
  double playbackRate,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_stop_clip_slot',
)
external int _nativeStopClipSlot(Pointer<Void> engine, int slotId);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_stop_clips_by_category',
)
external int _nativeStopClipsByCategory(Pointer<Void> engine, int category);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_engine_stop_all_clips')
external int _nativeStopAllClips(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_pause_clip_slot',
)
external int _nativePauseClipSlot(Pointer<Void> engine, int slotId, int paused);

@Native<Int32 Function(Pointer<Void>, Uint32, Float)>(
  symbol: 'tunner_engine_set_clip_gain',
)
external int _nativeSetClipGain(Pointer<Void> engine, int slotId, double gain);

@Native<Int32 Function(Pointer<Void>, Uint32, Float)>(
  symbol: 'tunner_engine_set_clip_playback_rate',
)
external int _nativeSetClipPlaybackRate(
  Pointer<Void> engine,
  int slotId,
  double rate,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_seek_clip_slot',
)
external int _nativeSeekClipSlot(
  Pointer<Void> engine,
  int slotId,
  int framePos,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_is_clip_slot_active',
)
external int _nativeIsClipSlotActive(Pointer<Void> engine, int slotId);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_active_clip_count',
)
external int _nativeGetActiveClipCount(Pointer<Void> engine);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_engine_get_active_synth_voice_count',
)
external int _nativeGetActiveSynthVoiceCount(Pointer<Void> engine);

@Native<
  Int32 Function(
    Pointer<Uint8>,
    IntPtr,
    Pointer<Pointer<Float>>,
    Pointer<Pointer<Float>>,
    Pointer<Uint32>,
    Pointer<Uint32>,
  )
>(symbol: 'tunner_engine_decode_memory')
external int _nativeDecodeMemory(
  Pointer<Uint8> data,
  int dataSize,
  Pointer<Pointer<Float>> outLeft,
  Pointer<Pointer<Float>> outRight,
  Pointer<Uint32> outFrameCount,
  Pointer<Uint32> outSampleRate,
);

@Native<
  Int32 Function(
    Pointer<Utf8>,
    Pointer<Pointer<Float>>,
    Pointer<Pointer<Float>>,
    Pointer<Uint32>,
    Pointer<Uint32>,
  )
>(symbol: 'tunner_engine_decode_file')
external int _nativeDecodeFile(
  Pointer<Utf8> filePath,
  Pointer<Pointer<Float>> outLeft,
  Pointer<Pointer<Float>> outRight,
  Pointer<Uint32> outFrameCount,
  Pointer<Uint32> outSampleRate,
);

@Native<Void Function(Pointer<Float>)>(symbol: 'tunner_engine_free_buffer')
external void _nativeFreeBuffer(Pointer<Float> ptr);

@Native<Double Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_clip_playhead',
)
external double _nativeGetClipPlayhead(Pointer<Void> engine, int slotId);

@Native<Uint32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_engine_get_clip_state',
)
external int _nativeGetClipState(Pointer<Void> engine, int slotId);

typedef _CreateC = Pointer<Void> Function(Uint32, Uint32);
typedef _CreateDart = Pointer<Void> Function(int, int);
typedef _DestroyC = Void Function(Pointer<Void>);
typedef _DestroyDart = void Function(Pointer<Void>);
typedef _HasMiniaudioC = Int32 Function();
typedef _HasMiniaudioDart = int Function();
typedef _StartDuplexC = Int32 Function(Pointer<Void>);
typedef _StartDuplexDart = int Function(Pointer<Void>);
typedef _StopDuplexC = Void Function(Pointer<Void>);
typedef _StopDuplexDart = void Function(Pointer<Void>);
typedef _IsRunningC = Int32 Function(Pointer<Void>);
typedef _IsRunningDart = int Function(Pointer<Void>);
typedef _DecodeMemoryC =
    Int32 Function(
      Pointer<Uint8>,
      IntPtr,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeMemoryDart =
    int Function(
      Pointer<Uint8>,
      int,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeFileC =
    Int32 Function(
      Pointer<Utf8>,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _DecodeFileDart =
    int Function(
      Pointer<Utf8>,
      Pointer<Pointer<Float>>,
      Pointer<Pointer<Float>>,
      Pointer<Uint32>,
      Pointer<Uint32>,
    );
typedef _FreeBufferC = Void Function(Pointer<Float>);
typedef _FreeBufferDart = void Function(Pointer<Float>);
typedef _EnqueueScalarC =
    Int32 Function(Pointer<Void>, Uint32, Uint32, Uint32, Uint32, Float, Float);
typedef _EnqueueScalarDart =
    int Function(Pointer<Void>, int, int, int, int, double, double);
typedef _WriteTrackPcmC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
    );
typedef _WriteTrackPcmDart =
    int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int);
typedef _ReadCapturePcmC =
    Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _ReadCapturePcmDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _SetMasterCapC = Int32 Function(Pointer<Void>, Int32);
typedef _SetMasterCapDart = int Function(Pointer<Void>, int);
typedef _ReadMasterPcmC =
    Int32 Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _ReadMasterPcmDart =
    int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _RenderBlockC =
    Void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Uint32);
typedef _RenderBlockDart =
    void Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, int);
typedef _RenderBlockPlanarC =
    Int32 Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
    );
typedef _RenderBlockPlanarDart =
    int Function(
      Pointer<Void>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      Pointer<Float>,
      int,
    );
typedef _GetMetersPtrC =
    Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>);
typedef _GetMetersPtrDart =
    Pointer<TunnerEngineMetersStruct> Function(Pointer<Void>);
typedef _ReadMetersC =
    Int32 Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>);
typedef _ReadMetersDart =
    int Function(Pointer<Void>, Pointer<TunnerEngineMetersStruct>);
typedef _GetQueueCapC = Uint32 Function();
typedef _GetQueueCapDart = int Function();
typedef _GetLookaheadC = Uint32 Function(Pointer<Void>);
typedef _GetLookaheadDart = int Function(Pointer<Void>);
typedef _GetSequencerC = Pointer<Void> Function(Pointer<Void>);
typedef _GetSequencerDart = Pointer<Void> Function(Pointer<Void>);
typedef _SetTrackSourceTypeC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SetTrackSourceTypeDart = int Function(Pointer<Void>, int, int);
typedef _GetTrackLoopC = Int32 Function(Pointer<Void>, Uint32);
typedef _GetTrackLoopDart = int Function(Pointer<Void>, int);
typedef _LoadTrackBufferC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Uint32,
    );
typedef _LoadTrackBufferDart =
    int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int, int);
typedef _SeekTrackC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SeekTrackDart = int Function(Pointer<Void>, int, int);
typedef _SincResampleMonoC =
    Uint32 Function(Pointer<Float>, Uint32, Pointer<Float>, Uint32, Double);
typedef _SincResampleMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, double);
typedef _WsolaStretchMonoC =
    Uint32 Function(
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
      Double,
      Uint32,
    );
typedef _WsolaStretchMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, double, int);
typedef _FreeverbCountC = Uint32 Function();
typedef _FreeverbCountDart = int Function();
typedef _FftConvolveMonoC =
    Uint32 Function(
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
      Pointer<Float>,
      Uint32,
    );
typedef _FftConvolveMonoDart =
    int Function(Pointer<Float>, int, Pointer<Float>, int, Pointer<Float>, int);
typedef _TriggerNoteC = Int32 Function(Pointer<Void>, Float, Uint32, Float);
typedef _TriggerNoteDart = int Function(Pointer<Void>, double, int, double);
typedef _EngineIntVoidC = Int32 Function(Pointer<Void>);
typedef _EngineIntVoidDart = int Function(Pointer<Void>);
typedef _PlayPcmClipC =
    Int32 Function(
      Pointer<Void>,
      Uint32,
      Uint32,
      Pointer<Float>,
      Pointer<Float>,
      Uint32,
      Uint32,
      Uint32,
      Float,
      Float,
    );
typedef _PlayPcmClipDart =
    int Function(
      Pointer<Void>,
      int,
      int,
      Pointer<Float>,
      Pointer<Float>,
      int,
      int,
      int,
      double,
      double,
    );
typedef _EngineIntU32C = Int32 Function(Pointer<Void>, Uint32);
typedef _EngineIntU32Dart = int Function(Pointer<Void>, int);
typedef _EngineIntU32U32C = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _EngineIntU32U32Dart = int Function(Pointer<Void>, int, int);
typedef _EngineIntU32FloatC = Int32 Function(Pointer<Void>, Uint32, Float);
typedef _EngineIntU32FloatDart = int Function(Pointer<Void>, int, double);
typedef _EngineDoubleU32C = Double Function(Pointer<Void>, Uint32);
typedef _EngineDoubleU32Dart = double Function(Pointer<Void>, int);
typedef _EngineU32U32C = Uint32 Function(Pointer<Void>, Uint32);
typedef _EngineU32U32Dart = int Function(Pointer<Void>, int);

typedef _GetPlaybackDeviceCountC = Int32 Function();
typedef _GetPlaybackDeviceCountDart = int Function();
typedef _GetPlaybackDeviceInfoC =
    Int32 Function(Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32);
typedef _GetPlaybackDeviceInfoDart =
    int Function(int, Pointer<Utf8>, int, Pointer<Utf8>, int);
typedef _ReconfigureC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _ReconfigureDart = int Function(Pointer<Void>, int, int);
typedef _SelectDeviceC = Int32 Function(Pointer<Void>, Pointer<Utf8>);
typedef _SelectDeviceDart = int Function(Pointer<Void>, Pointer<Utf8>);

@Native<Int32 Function()>(symbol: 'tunner_engine_get_playback_device_count')
external int _nativeGetPlaybackDeviceCount();

@Native<Int32 Function(Uint32, Pointer<Utf8>, Uint32, Pointer<Utf8>, Uint32)>(
  symbol: 'tunner_engine_get_playback_device_info',
)
external int _nativeGetPlaybackDeviceInfo(
  int index,
  Pointer<Utf8> outName,
  int maxNameLen,
  Pointer<Utf8> outId,
  int maxIdLen,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_engine_reconfigure',
)
external int _nativeReconfigure(
  Pointer<Void> engine,
  int sampleRate,
  int blockSize,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>)>(
  symbol: 'tunner_engine_select_output_device',
)
external int _nativeSelectOutputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> deviceId,
);

@Native<Int32 Function(Pointer<Void>, Pointer<Utf8>)>(
  symbol: 'tunner_engine_select_cue_output_device',
)
external int _nativeSelectCueOutputDevice(
  Pointer<Void> engine,
  Pointer<Utf8> deviceId,
);

class _NativeEngineResources {
  Pointer<Void> enginePtr = nullptr;
  _DestroyDart? destroyFn;
  Pointer<TunnerEngineMetersStruct>? metersCopyBuf;
  Pointer<Float>? scratchLeft;
  int scratchLeftCap = 0;
  Pointer<Float>? scratchRight;
  int scratchRightCap = 0;
  Pointer<Float>? scratchCapLeft;
  int scratchCapLeftCap = 0;
  Pointer<Float>? scratchCapRight;
  int scratchCapRightCap = 0;
  Pointer<Float>? scratchInterleavedIn;
  int scratchInterleavedInCap = 0;
  Pointer<Float>? scratchInterleavedOut;
  int scratchInterleavedOutCap = 0;

  void release() {
    if (enginePtr != nullptr && destroyFn != null) {
      destroyFn!(enginePtr);
      enginePtr = nullptr;
    }
    if (metersCopyBuf != null) {
      calloc.free(metersCopyBuf!);
      metersCopyBuf = null;
    }
    if (scratchLeft != null) {
      calloc.free(scratchLeft!);
      scratchLeft = null;
      scratchLeftCap = 0;
    }
    if (scratchRight != null) {
      calloc.free(scratchRight!);
      scratchRight = null;
      scratchRightCap = 0;
    }
    if (scratchCapLeft != null) {
      calloc.free(scratchCapLeft!);
      scratchCapLeft = null;
      scratchCapLeftCap = 0;
    }
    if (scratchCapRight != null) {
      calloc.free(scratchCapRight!);
      scratchCapRight = null;
      scratchCapRightCap = 0;
    }
    if (scratchInterleavedIn != null) {
      calloc.free(scratchInterleavedIn!);
      scratchInterleavedIn = null;
      scratchInterleavedInCap = 0;
    }
    if (scratchInterleavedOut != null) {
      calloc.free(scratchInterleavedOut!);
      scratchInterleavedOut = null;
      scratchInterleavedOutCap = 0;
    }
  }
}

/// Wrapper FFI del motor nativo de audio en tiempo real (`libtunner_audio_engine`).
/// Administra la vida util del grafo pull en C11, cola SPSC Dart -> C y lectura de medidores
/// en memoria compartida sin asignaciones en el callback.
class NativeAudioEngineFfi implements INativeAudioEnginePort {
  static const int trackSequencer = 0;
  static const int trackMetronome = 1;
  static const int trackSynthPoly = 2;
  static const int trackDiapason = 3;
  static const int trackPcmClips = 4;
  static const int trackDrone = 5;
  static const int trackTimeline = 6;
  static final Finalizer<_NativeEngineResources> _finalizer =
      Finalizer<_NativeEngineResources>((res) => res.release());

  @override
  final int sampleRate;
  final int blockSize;
  final bool masterLimiterEnabled;
  final double masterLimiterThresholdDb;
  final double masterLimiterReleaseMs;
  final _NativeEngineResources _res = _NativeEngineResources();

  DynamicLibrary? _customDylib;
  bool _isNativeAvailable = false;
  bool _isDisposed = false;

  late final _HasMiniaudioDart _hasMiniaudioFn;
  late final _StartDuplexDart _startDuplexFn;
  late final _StopDuplexDart _stopDuplexFn;
  late final _IsRunningDart _isRunningFn;
  late final _EnqueueScalarDart _enqueueScalarFn;
  late final _WriteTrackPcmDart _writeTrackPcmFn;
  late final _ReadCapturePcmDart _readCapturePcmFn;
  late final _SetMasterCapDart _setMasterCapFn;
  late final _ReadMasterPcmDart _readMasterPcmFn;
  late final _RenderBlockDart _renderBlockFn;
  late final _RenderBlockPlanarDart _renderBlockPlanarFn;
  late final _GetMetersPtrDart _getMetersPtrFn;
  late final _ReadMetersDart _readMetersFn;
  late final _GetQueueCapDart _getQueueCapFn;
  late final _GetLookaheadDart _getLookaheadFn;
  late final _GetSequencerDart _getSequencerFn;
  late final _SetTrackSourceTypeDart _setTrackSourceTypeFn;
  late final _GetTrackLoopDart _getTrackLoopFn;
  late final _LoadTrackBufferDart _loadTrackBufferFn;
  late final _SeekTrackDart _seekTrackFn;
  late final _SincResampleMonoDart _sincResampleMonoFn;
  late final _WsolaStretchMonoDart _wsolaStretchMonoFn;
  late final _FreeverbCountDart _freeverbCombCountFn;
  late final _FreeverbCountDart _freeverbAllpassCountFn;
  late final _FftConvolveMonoDart _fftConvolveMonoFn;
  late final _TriggerNoteDart _triggerNoteFn;
  late final _EngineIntVoidDart _stopPolyNotesFn;
  late final _PlayPcmClipDart _playPcmClipFn;
  late final _EngineIntU32Dart _stopClipSlotFn;
  late final _EngineIntU32Dart _stopClipsByCategoryFn;
  late final _EngineIntVoidDart _stopAllClipsFn;
  late final _EngineIntU32U32Dart _pauseClipSlotFn;
  late final _EngineIntU32FloatDart _setClipGainFn;
  late final _EngineIntU32FloatDart _setClipPlaybackRateFn;
  late final _EngineIntU32U32Dart _seekClipSlotFn;
  late final _EngineIntU32Dart _isClipSlotActiveFn;
  late final _EngineIntVoidDart _getActiveClipCountFn;
  late final _EngineIntVoidDart _getActiveSynthVoiceCountFn;
  late final _DecodeMemoryDart _decodeMemoryFn;
  late final _DecodeFileDart _decodeFileFn;
  late final _FreeBufferDart _freeBufferFn;
  late final _EngineDoubleU32Dart _getClipPlayheadFn;
  late final _EngineU32U32Dart _getClipStateFn;
  late final _GetPlaybackDeviceCountDart _getPlaybackDeviceCountFn;
  late final _GetPlaybackDeviceInfoDart _getPlaybackDeviceInfoFn;
  late final _ReconfigureDart _reconfigureFn;
  late final _SelectDeviceDart _selectOutputDeviceFn;
  late final _SelectDeviceDart _selectCueOutputDeviceFn;

  NativeAudioEngineFfi({
    this.sampleRate = 48000,
    this.blockSize = 256,
    this.masterLimiterEnabled = true,
    this.masterLimiterThresholdDb = -0.3,
    this.masterLimiterReleaseMs = 50.0,
    String? customLibraryPath,
  }) {
    _finalizer.attach(this, _res, detach: this);
    _init(customLibraryPath);
    if (_isNativeAvailable && masterLimiterEnabled) {
      setMasterLimiter(
        enabled: masterLimiterEnabled,
        thresholdDb: masterLimiterThresholdDb,
        releaseMs: masterLimiterReleaseMs,
      );
    }
  }

  void _init(String? customLibraryPath) {
    try {
      final _CreateDart createFn;
      if (customLibraryPath != null) {
        final file = File(customLibraryPath);
        if (customLibraryPath.isEmpty ||
            !file.isAbsolute ||
            !file.existsSync()) {
          throw ArgumentError.value(
            customLibraryPath,
            'customLibraryPath',
            'Debe ser una ruta absoluta existente hacia la biblioteca nativa.',
          );
        }
        final dylib = DynamicLibrary.open(file.path);
        _customDylib = dylib;
        createFn = dylib.lookupFunction<_CreateC, _CreateDart>(
          'tunner_engine_create',
        );
        _res.destroyFn = dylib.lookupFunction<_DestroyC, _DestroyDart>(
          'tunner_engine_destroy',
        );
        _hasMiniaudioFn = dylib
            .lookupFunction<_HasMiniaudioC, _HasMiniaudioDart>(
              'tunner_engine_has_miniaudio',
            );
        _startDuplexFn = dylib.lookupFunction<_StartDuplexC, _StartDuplexDart>(
          'tunner_engine_start_duplex',
        );
        _stopDuplexFn = dylib.lookupFunction<_StopDuplexC, _StopDuplexDart>(
          'tunner_engine_stop_duplex',
        );
        _isRunningFn = dylib.lookupFunction<_IsRunningC, _IsRunningDart>(
          'tunner_engine_is_running',
        );
        _enqueueScalarFn = dylib
            .lookupFunction<_EnqueueScalarC, _EnqueueScalarDart>(
              'tunner_engine_enqueue_scalar',
            );
        _writeTrackPcmFn = dylib
            .lookupFunction<_WriteTrackPcmC, _WriteTrackPcmDart>(
              'tunner_engine_write_track_pcm',
            );
        _readCapturePcmFn = dylib
            .lookupFunction<_ReadCapturePcmC, _ReadCapturePcmDart>(
              'tunner_engine_read_capture_pcm',
            );
        _setMasterCapFn = dylib
            .lookupFunction<_SetMasterCapC, _SetMasterCapDart>(
              'tunner_engine_set_master_capture_enabled',
            );
        _readMasterPcmFn = dylib
            .lookupFunction<_ReadMasterPcmC, _ReadMasterPcmDart>(
              'tunner_engine_read_master_pcm',
            );
        _renderBlockFn = dylib.lookupFunction<_RenderBlockC, _RenderBlockDart>(
          'tunner_engine_render_block',
        );
        _renderBlockPlanarFn = dylib
            .lookupFunction<_RenderBlockPlanarC, _RenderBlockPlanarDart>(
              'tunner_engine_render_block_planar',
            );
        _getMetersPtrFn = dylib
            .lookupFunction<_GetMetersPtrC, _GetMetersPtrDart>(
              'tunner_engine_get_meters_ptr',
            );
        _readMetersFn = dylib.lookupFunction<_ReadMetersC, _ReadMetersDart>(
          'tunner_engine_read_meters',
        );
        _getQueueCapFn = dylib.lookupFunction<_GetQueueCapC, _GetQueueCapDart>(
          'tunner_engine_get_command_queue_capacity',
        );
        _getLookaheadFn = dylib
            .lookupFunction<_GetLookaheadC, _GetLookaheadDart>(
              'tunner_engine_get_lookahead_samples',
            );
        _getSequencerFn = dylib
            .lookupFunction<_GetSequencerC, _GetSequencerDart>(
              'tunner_engine_get_sequencer',
            );
        _setTrackSourceTypeFn = dylib
            .lookupFunction<_SetTrackSourceTypeC, _SetTrackSourceTypeDart>(
              'tunner_engine_set_track_source_type',
            );
        _getTrackLoopFn = dylib
            .lookupFunction<_GetTrackLoopC, _GetTrackLoopDart>(
              'tunner_engine_get_track_loop',
            );
        _loadTrackBufferFn = dylib
            .lookupFunction<_LoadTrackBufferC, _LoadTrackBufferDart>(
              'tunner_engine_load_track_buffer',
            );
        _seekTrackFn = dylib.lookupFunction<_SeekTrackC, _SeekTrackDart>(
          'tunner_engine_seek_track',
        );
        _sincResampleMonoFn = dylib
            .lookupFunction<_SincResampleMonoC, _SincResampleMonoDart>(
              'tunner_sinc_resample_mono',
            );
        _wsolaStretchMonoFn = dylib
            .lookupFunction<_WsolaStretchMonoC, _WsolaStretchMonoDart>(
              'tunner_wsola_stretch_mono',
            );
        _freeverbCombCountFn = dylib
            .lookupFunction<_FreeverbCountC, _FreeverbCountDart>(
              'tunner_freeverb_get_comb_count',
            );
        _freeverbAllpassCountFn = dylib
            .lookupFunction<_FreeverbCountC, _FreeverbCountDart>(
              'tunner_freeverb_get_allpass_count',
            );
        _fftConvolveMonoFn = dylib
            .lookupFunction<_FftConvolveMonoC, _FftConvolveMonoDart>(
              'tunner_fft_convolve_mono',
            );
        _triggerNoteFn = dylib.lookupFunction<_TriggerNoteC, _TriggerNoteDart>(
          'tunner_engine_trigger_note',
        );
        _stopPolyNotesFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_stop_poly_notes',
            );
        _playPcmClipFn = dylib.lookupFunction<_PlayPcmClipC, _PlayPcmClipDart>(
          'tunner_engine_play_pcm_clip',
        );
        _stopClipSlotFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_stop_clip_slot',
            );
        _stopClipsByCategoryFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_stop_clips_by_category',
            );
        _stopAllClipsFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_stop_all_clips',
            );
        _pauseClipSlotFn = dylib
            .lookupFunction<_EngineIntU32U32C, _EngineIntU32U32Dart>(
              'tunner_engine_pause_clip_slot',
            );
        _setClipGainFn = dylib
            .lookupFunction<_EngineIntU32FloatC, _EngineIntU32FloatDart>(
              'tunner_engine_set_clip_gain',
            );
        _setClipPlaybackRateFn = dylib
            .lookupFunction<_EngineIntU32FloatC, _EngineIntU32FloatDart>(
              'tunner_engine_set_clip_playback_rate',
            );
        _seekClipSlotFn = dylib
            .lookupFunction<_EngineIntU32U32C, _EngineIntU32U32Dart>(
              'tunner_engine_seek_clip_slot',
            );
        _isClipSlotActiveFn = dylib
            .lookupFunction<_EngineIntU32C, _EngineIntU32Dart>(
              'tunner_engine_is_clip_slot_active',
            );
        _getActiveClipCountFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_get_active_clip_count',
            );
        _getActiveSynthVoiceCountFn = dylib
            .lookupFunction<_EngineIntVoidC, _EngineIntVoidDart>(
              'tunner_engine_get_active_synth_voice_count',
            );
        _decodeMemoryFn = dylib
            .lookupFunction<_DecodeMemoryC, _DecodeMemoryDart>(
              'tunner_engine_decode_memory',
            );
        _decodeFileFn = dylib.lookupFunction<_DecodeFileC, _DecodeFileDart>(
          'tunner_engine_decode_file',
        );
        _freeBufferFn = dylib.lookupFunction<_FreeBufferC, _FreeBufferDart>(
          'tunner_engine_free_buffer',
        );
        _getClipPlayheadFn = dylib
            .lookupFunction<_EngineDoubleU32C, _EngineDoubleU32Dart>(
              'tunner_engine_get_clip_playhead',
            );
        _getClipStateFn = dylib
            .lookupFunction<_EngineU32U32C, _EngineU32U32Dart>(
              'tunner_engine_get_clip_state',
            );
        _getPlaybackDeviceCountFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceCountC,
              _GetPlaybackDeviceCountDart
            >('tunner_engine_get_playback_device_count');
        _getPlaybackDeviceInfoFn = dylib
            .lookupFunction<
              _GetPlaybackDeviceInfoC,
              _GetPlaybackDeviceInfoDart
            >('tunner_engine_get_playback_device_info');
        _reconfigureFn = dylib.lookupFunction<_ReconfigureC, _ReconfigureDart>(
          'tunner_engine_reconfigure',
        );
        _selectOutputDeviceFn = dylib
            .lookupFunction<_SelectDeviceC, _SelectDeviceDart>(
              'tunner_engine_select_output_device',
            );
        _selectCueOutputDeviceFn = dylib
            .lookupFunction<_SelectDeviceC, _SelectDeviceDart>(
              'tunner_engine_select_cue_output_device',
            );
      } else {
        createFn = _nativeCreate;
        _res.destroyFn = _nativeDestroy;
        _hasMiniaudioFn = _nativeHasMiniaudio;
        _startDuplexFn = _nativeStartDuplex;
        _stopDuplexFn = _nativeStopDuplex;
        _isRunningFn = _nativeIsRunning;
        _enqueueScalarFn = _nativeEnqueueScalar;
        _writeTrackPcmFn = _nativeWriteTrackPcm;
        _readCapturePcmFn = _nativeReadCapturePcm;
        _setMasterCapFn = _nativeSetMasterCaptureEnabled;
        _readMasterPcmFn = _nativeReadMasterPcm;
        _renderBlockFn = _nativeRenderBlock;
        _renderBlockPlanarFn = _nativeRenderBlockPlanar;
        _getMetersPtrFn = _nativeGetMetersPtr;
        _readMetersFn = _nativeReadMeters;
        _getQueueCapFn = _nativeGetCommandQueueCapacity;
        _getLookaheadFn = _nativeGetLookaheadSamples;
        _getSequencerFn = _nativeGetSequencer;
        _setTrackSourceTypeFn = _nativeSetTrackSourceType;
        _getTrackLoopFn = _nativeGetTrackLoop;
        _loadTrackBufferFn = _nativeLoadTrackBuffer;
        _seekTrackFn = _nativeSeekTrack;
        _sincResampleMonoFn = _nativeSincResampleMono;
        _wsolaStretchMonoFn = _nativeWsolaStretchMono;
        _freeverbCombCountFn = _nativeFreeverbCombCount;
        _freeverbAllpassCountFn = _nativeFreeverbAllpassCount;
        _fftConvolveMonoFn = _nativeFftConvolveMono;
        _triggerNoteFn = _nativeTriggerNote;
        _stopPolyNotesFn = _nativeStopPolyNotes;
        _playPcmClipFn = _nativePlayPcmClip;
        _stopClipSlotFn = _nativeStopClipSlot;
        _stopClipsByCategoryFn = _nativeStopClipsByCategory;
        _stopAllClipsFn = _nativeStopAllClips;
        _pauseClipSlotFn = _nativePauseClipSlot;
        _setClipGainFn = _nativeSetClipGain;
        _setClipPlaybackRateFn = _nativeSetClipPlaybackRate;
        _seekClipSlotFn = _nativeSeekClipSlot;
        _isClipSlotActiveFn = _nativeIsClipSlotActive;
        _getActiveClipCountFn = _nativeGetActiveClipCount;
        _getActiveSynthVoiceCountFn = _nativeGetActiveSynthVoiceCount;
        _decodeMemoryFn = _nativeDecodeMemory;
        _decodeFileFn = _nativeDecodeFile;
        _freeBufferFn = _nativeFreeBuffer;
        _getClipPlayheadFn = _nativeGetClipPlayhead;
        _getClipStateFn = _nativeGetClipState;
        _getPlaybackDeviceCountFn = _nativeGetPlaybackDeviceCount;
        _getPlaybackDeviceInfoFn = _nativeGetPlaybackDeviceInfo;
        _reconfigureFn = _nativeReconfigure;
        _selectOutputDeviceFn = _nativeSelectOutputDevice;
        _selectCueOutputDeviceFn = _nativeSelectCueOutputDevice;
      }

      final ptr = createFn(sampleRate, blockSize);
      if (ptr == nullptr) {
        throw StateError('No se pudo asignar TunnerAudioEngine nativo.');
      }
      _res.enginePtr = ptr;
      _res.metersCopyBuf = calloc<TunnerEngineMetersStruct>();
      _isNativeAvailable = true;
    } catch (_) {
      _customDylib = null;
      _isNativeAvailable = false;
      _res.release();
    }
  }

  DynamicLibrary? get customDynamicLibrary => _customDylib;
  Pointer<Void> get nativeEnginePointer =>
      isNativeAvailable ? _res.enginePtr : nullptr;
  @override
  bool get isNativeAvailable => _isNativeAvailable && !_isDisposed;
  int get maxTracks => kTunnerEngineMaxTracks;
  int get maxBuses => kTunnerEngineMaxBuses;

  bool get hasMiniaudio => isNativeAvailable && _hasMiniaudioFn() == 1;

  bool get isDuplexRunning =>
      isNativeAvailable && _isRunningFn(_res.enginePtr) == 1;

  int get commandQueueCapacity => isNativeAvailable ? _getQueueCapFn() : 0;

  int get lookaheadSamples =>
      isNativeAvailable ? _getLookaheadFn(_res.enginePtr) : 0;

  int get freeverbCombCount => isNativeAvailable ? _freeverbCombCountFn() : 0;

  int get freeverbAllPassCount =>
      isNativeAvailable ? _freeverbAllpassCountFn() : 0;

  bool getTrackLoop(int trackIndex) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return false;
    }
    return _getTrackLoopFn(_res.enginePtr, trackIndex) == 1;
  }

  Pointer<Void> get sharedMetersAddress {
    if (!isNativeAvailable) return nullptr;
    return _getMetersPtrFn(_res.enginePtr).cast<Void>();
  }

  Pointer<Void> get sequencerPointer {
    if (!isNativeAvailable) return nullptr;
    return _getSequencerFn(_res.enginePtr);
  }

  @override
  List<AudioDeviceEntity> listPlaybackDevices() {
    if (!isNativeAvailable) {
      return [
        AudioDeviceEntity.defaultOutput(),
        AudioDeviceEntity.cueHeadphones(),
      ];
    }
    try {
      final count = _getPlaybackDeviceCountFn();
      final devices = <AudioDeviceEntity>[];
      for (int i = 0; i < count; i++) {
        final namePtr = calloc<Char>(256).cast<Utf8>();
        final idPtr = calloc<Char>(256).cast<Utf8>();
        try {
          final rc = _getPlaybackDeviceInfoFn(i, namePtr, 256, idPtr, 256);
          if (rc == 0) {
            final name = namePtr.toDartString();
            final id = idPtr.toDartString();
            devices.add(
              AudioDeviceEntity(
                id: id.isNotEmpty ? id : 'playback_$i',
                label: name.isNotEmpty ? name : 'Dispositivo $i',
                direction: AudioDeviceDirection.output,
                channels: 2,
                supportedSampleRates: [44100, 48000, 96000],
              ),
            );
          }
        } finally {
          calloc.free(namePtr);
          calloc.free(idPtr);
        }
      }
      if (devices.isEmpty) {
        return [
          AudioDeviceEntity.defaultOutput(),
          AudioDeviceEntity.cueHeadphones(),
        ];
      }
      return devices;
    } catch (_) {
      return [
        AudioDeviceEntity.defaultOutput(),
        AudioDeviceEntity.cueHeadphones(),
      ];
    }
  }

  @override
  int reconfigure({required int sampleRate, required int blockSize}) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    return _reconfigureFn(_res.enginePtr, sampleRate, blockSize);
  }

  @override
  int selectOutputDevice(String deviceId) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    final ptr = deviceId.toNativeUtf8();
    try {
      return _selectOutputDeviceFn(_res.enginePtr, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  @override
  int selectCueOutputDevice(String deviceId) {
    if (!isNativeAvailable || _res.enginePtr == nullptr) return -1;
    final ptr = deviceId.toNativeUtf8();
    try {
      return _selectCueOutputDeviceFn(_res.enginePtr, ptr);
    } finally {
      calloc.free(ptr);
    }
  }

  int setTrackSourceType(int trackIndex, int sourceType) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _setTrackSourceTypeFn(_res.enginePtr, trackIndex, sourceType);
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

  void stopDuplex() {
    if (!isNativeAvailable) return;
    _stopDuplexFn(_res.enginePtr);
  }

  int setTrackGainDb(int trackIndex, double gainDb, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackGainDb,
      trackIndex,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  int setTrackPan(int trackIndex, double pan, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackPan,
      trackIndex,
      0,
      0,
      pan,
      rampMs,
    );
  }

  int setTrackMute(int trackIndex, bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setTrackMute,
      trackIndex,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackPaused(int trackIndex, bool paused) {
    return _enqueue(
      TunnerEngineCommandType.setTrackPaused,
      trackIndex,
      0,
      paused ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackSolo(int trackIndex, bool solo) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSolo,
      trackIndex,
      0,
      solo ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackRouteBus(int trackIndex, int busIndex) {
    final unassign = busIndex < 0 ? 0xFFFFFFFF : 0;
    return _enqueue(
      TunnerEngineCommandType.setTrackRouteBus,
      trackIndex,
      busIndex < 0 ? 0 : busIndex,
      unassign,
      0.0,
      0.0,
    );
  }

  int setTrackSendDb(
    int trackIndex,
    int busIndex,
    double sendDb, {
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSendDb,
      trackIndex,
      busIndex,
      0,
      sendDb,
      rampMs,
    );
  }

  int setTrackSineSource(
    int trackIndex, {
    required double frequencyHz,
    double amplitude = 1.0,
    bool active = true,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackSourceSine,
      trackIndex,
      0,
      active ? 1 : 0,
      frequencyHz,
      amplitude,
    );
  }

  int setBusGainDb(int busIndex, double gainDb, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setBusGainDb,
      busIndex,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  int setBusPan(int busIndex, double pan, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setBusPan,
      busIndex,
      0,
      0,
      pan,
      rampMs,
    );
  }

  int setBusMute(int busIndex, bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setBusMute,
      busIndex,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setBusSolo(int busIndex, bool solo) {
    return _enqueue(
      TunnerEngineCommandType.setBusSolo,
      busIndex,
      0,
      solo ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterGainDb(double gainDb, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setMasterGainDb,
      0,
      0,
      0,
      gainDb,
      rampMs,
    );
  }

  @override
  int setMasterMute(bool muted) {
    return _enqueue(
      TunnerEngineCommandType.setMasterMute,
      0,
      0,
      muted ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterLimiter({
    required bool enabled,
    double thresholdDb = -0.3,
    double releaseMs = 50.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setMasterLimiter,
      0,
      0,
      enabled ? 1 : 0,
      thresholdDb,
      releaseMs,
    );
  }

  @override
  int setMasterEqBand(
    int band, {
    required double gainLinear,
    bool kill = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setMasterEqBand,
      0,
      band.clamp(0, 2),
      kill ? 1 : 0,
      gainLinear,
      rampMs,
    );
  }

  @override
  int setMasterEqBypass(bool bypassed, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setMasterEqBypass,
      0,
      0,
      bypassed ? 1 : 0,
      rampMs,
      0.0,
    );
  }

  @override
  int setMasterCompThreshold(double thresholdDb) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompThreshold,
      0,
      0,
      0,
      thresholdDb,
      0.0,
    );
  }

  @override
  int setMasterCompRatio(double ratio) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompRatio,
      0,
      0,
      0,
      ratio,
      0.0,
    );
  }

  @override
  int setMasterCompBypass(bool bypassed) {
    return _enqueue(
      TunnerEngineCommandType.setMasterCompBypass,
      0,
      0,
      bypassed ? 1 : 0,
      0.0,
      0.0,
    );
  }

  @override
  int setMasterMono(bool mono) {
    return _enqueue(
      TunnerEngineCommandType.setMasterMono,
      0,
      0,
      mono ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setTrackEqBand(
    int trackIndex,
    int band, {
    required double gainLinear,
    bool kill = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackEqBand,
      trackIndex,
      band.clamp(0, 2),
      kill ? 1 : 0,
      gainLinear,
      rampMs,
    );
  }

  int setTrackEqBypass(int trackIndex, bool bypassed, {double rampMs = 5.0}) {
    return _enqueue(
      TunnerEngineCommandType.setTrackEqBypass,
      trackIndex,
      0,
      bypassed ? 1 : 0,
      rampMs,
      0.0,
    );
  }

  int setTrackFilter(
    int trackIndex,
    double position, {
    bool bypassed = false,
    double rampMs = 5.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackFilter,
      trackIndex,
      0,
      bypassed ? 1 : 0,
      position,
      rampMs,
    );
  }

  int setTrackDelay(
    int trackIndex, {
    required bool active,
    required int delaySamples,
    double feedback = 0.4,
    double dryWet = 0.5,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackDelay,
      trackIndex,
      delaySamples.clamp(1, 65535),
      active ? 1 : 0,
      feedback,
      dryWet,
    );
  }

  int setTrackTimePitch(
    int trackIndex, {
    required bool keyLock,
    required double tempoRatio,
    double pitchSemitones = 0.0,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setTrackTimePitch,
      trackIndex,
      0,
      keyLock ? 1 : 0,
      tempoRatio,
      pitchSemitones,
    );
  }

  int setTrackLoop(int trackIndex, bool loopEnabled) {
    return _enqueue(
      TunnerEngineCommandType.setTrackLoop,
      trackIndex,
      0,
      loopEnabled ? 1 : 0,
      0.0,
      0.0,
    );
  }

  int setBusReverb(
    int busIndex, {
    required bool active,
    double roomSize = 0.5,
    double damping = 0.5,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setBusReverb,
      busIndex,
      0,
      active ? 1 : 0,
      roomSize,
      damping,
    );
  }

  int setBusReverbMix(
    int busIndex, {
    required double wet,
    double width = 1.0,
    bool bypassed = false,
  }) {
    return _enqueue(
      TunnerEngineCommandType.setBusReverbMix,
      busIndex,
      0,
      bypassed ? 1 : 0,
      wet,
      width,
    );
  }

  int loadTrackBuffer(
    int trackIndex,
    Float32List left, {
    Float32List? right,
    bool loop = false,
  }) {
    if (!isNativeAvailable ||
        trackIndex < 0 ||
        trackIndex >= maxTracks ||
        left.isEmpty) {
      return -1;
    }
    final frames = right == null
        ? left.length
        : math.min(left.length, right.length);
    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    ptrL.asTypedList(frames).setRange(0, frames, left);
    ptrR.asTypedList(frames).setRange(0, frames, right ?? left);
    return _loadTrackBufferFn(
      _res.enginePtr,
      trackIndex,
      ptrL,
      ptrR,
      frames,
      loop ? 1 : 0,
    );
  }

  int seekTrack(int trackIndex, int framePos) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    return _seekTrackFn(_res.enginePtr, trackIndex, math.max(0, framePos));
  }

  Float32List sincResampleMono(Float32List input, {required double rateRatio}) {
    if (!isNativeAvailable || input.isEmpty) return Float32List(0);
    final safeRate = rateRatio.clamp(0.25, 4.0);
    final maxOut = (input.length / safeRate).ceil() + 64;
    final inPtr = _ensureScratchLeft(input.length);
    final outPtr = _ensureScratchRight(maxOut);
    inPtr.asTypedList(input.length).setRange(0, input.length, input);
    final produced = _sincResampleMonoFn(
      inPtr,
      input.length,
      outPtr,
      maxOut,
      safeRate,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  Float32List wsolaStretchMono(
    Float32List input, {
    required double tempoRatio,
    int? sampleRate,
  }) {
    if (!isNativeAvailable || input.isEmpty) return Float32List(0);
    final safeTempo = tempoRatio.clamp(0.5, 2.0);
    final maxOut = (input.length / safeTempo).ceil() + 2048;
    final inPtr = _ensureScratchLeft(input.length);
    final outPtr = _ensureScratchRight(maxOut);
    inPtr.asTypedList(input.length).setRange(0, input.length, input);
    final produced = _wsolaStretchMonoFn(
      inPtr,
      input.length,
      outPtr,
      maxOut,
      safeTempo,
      sampleRate ?? this.sampleRate,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  Float32List fftConvolveMono(Float32List signal, Float32List ir) {
    if (!isNativeAvailable || signal.isEmpty || ir.isEmpty) {
      return Float32List(0);
    }
    final maxOut = signal.length + ir.length - 1;
    final sigPtr = _ensureScratchLeft(signal.length);
    final irPtr = _ensureScratchCapLeft(ir.length);
    final outPtr = _ensureScratchRight(maxOut);
    sigPtr.asTypedList(signal.length).setRange(0, signal.length, signal);
    irPtr.asTypedList(ir.length).setRange(0, ir.length, ir);
    final produced = _fftConvolveMonoFn(
      sigPtr,
      signal.length,
      irPtr,
      ir.length,
      outPtr,
      maxOut,
    );
    return Float32List.fromList(outPtr.asTypedList(produced));
  }

  int writeTrackPcm(int trackIndex, Float32List left, Float32List right) {
    if (!isNativeAvailable || trackIndex < 0 || trackIndex >= maxTracks) {
      return -1;
    }
    final frames = left.length < right.length ? left.length : right.length;
    if (frames <= 0) return 0;

    final ptrL = _ensureScratchLeft(frames);
    final ptrR = _ensureScratchRight(frames);
    ptrL.asTypedList(frames).setRange(0, frames, left);
    ptrR.asTypedList(frames).setRange(0, frames, right);
    return _writeTrackPcmFn(_res.enginePtr, trackIndex, ptrL, ptrR, frames);
  }

  int readCapturePcm(Float32List leftOut, Float32List rightOut, int maxFrames) {
    if (!isNativeAvailable || maxFrames <= 0) return -1;
    final limit = [
      maxFrames,
      leftOut.length,
      rightOut.length,
    ].reduce((a, b) => a < b ? a : b);
    if (limit <= 0) return 0;

    final ptrL = _ensureScratchLeft(limit);
    final ptrR = _ensureScratchRight(limit);
    final readCount = _readCapturePcmFn(_res.enginePtr, ptrL, ptrR, limit);
    if (readCount > 0) {
      leftOut.setRange(0, readCount, ptrL.asTypedList(readCount));
      rightOut.setRange(0, readCount, ptrR.asTypedList(readCount));
    }
    return readCount;
  }

  @override
  int setMasterCaptureEnabled(bool enabled) {
    if (!isNativeAvailable) return -1;
    return _setMasterCapFn(_res.enginePtr, enabled ? 1 : 0);
  }

  @override
  int readMasterCapturePcm(
    Float32List leftOut,
    Float32List rightOut,
    int maxFrames,
  ) {
    if (!isNativeAvailable || maxFrames <= 0) return -1;
    final limit = [
      maxFrames,
      leftOut.length,
      rightOut.length,
    ].reduce((a, b) => a < b ? a : b);
    if (limit <= 0) return 0;

    final ptrL = _ensureScratchLeft(limit);
    final ptrR = _ensureScratchRight(limit);
    final readCount = _readMasterPcmFn(_res.enginePtr, ptrL, ptrR, limit);
    if (readCount > 0) {
      leftOut.setRange(0, readCount, ptrL.asTypedList(readCount));
      rightOut.setRange(0, readCount, ptrR.asTypedList(readCount));
    }
    return readCount;
  }

  int renderBlock({
    required Float32List leftOut,
    required Float32List rightOut,
    Float32List? captureLeftIn,
    Float32List? captureRightIn,
    int? frameCount,
  }) {
    if (!isNativeAvailable) return -1;
    final frames =
        frameCount ??
        (leftOut.length < rightOut.length ? leftOut.length : rightOut.length);
    if (frames <= 0 || leftOut.length < frames || rightOut.length < frames) {
      return -1;
    }

    final outL = _ensureScratchLeft(frames);
    final outR = _ensureScratchRight(frames);
    Pointer<Float> capL = nullptr;
    Pointer<Float> capR = nullptr;
    if (captureLeftIn != null &&
        captureRightIn != null &&
        captureLeftIn.length >= frames &&
        captureRightIn.length >= frames) {
      capL = _ensureScratchCapLeft(frames);
      capR = _ensureScratchCapRight(frames);
      capL.asTypedList(frames).setRange(0, frames, captureLeftIn);
      capR.asTypedList(frames).setRange(0, frames, captureRightIn);
    }

    final rc = _renderBlockPlanarFn(
      _res.enginePtr,
      capL,
      capR,
      outL,
      outR,
      frames,
    );
    if (rc == 0) {
      leftOut.setRange(0, frames, outL.asTypedList(frames));
      rightOut.setRange(0, frames, outR.asTypedList(frames));
    }
    return rc;
  }

  int renderBlockInterleaved({
    required Float32List stereoOut,
    Float32List? captureIn,
    required int frameCount,
  }) {
    if (!isNativeAvailable ||
        frameCount <= 0 ||
        stereoOut.length < frameCount * 2) {
      return -1;
    }
    final outPtr = _ensureScratchInterleavedOut(frameCount * 2);
    Pointer<Float> capPtr = nullptr;
    if (captureIn != null && captureIn.length >= frameCount * 2) {
      capPtr = _ensureScratchInterleavedIn(frameCount * 2);
      capPtr.asTypedList(frameCount * 2).setRange(0, frameCount * 2, captureIn);
    }
    _renderBlockFn(_res.enginePtr, capPtr, outPtr, frameCount);
    stereoOut.setRange(0, frameCount * 2, outPtr.asTypedList(frameCount * 2));
    return 0;
  }

  TunnerEngineMetersSnapshot readMeters() {
    if (!isNativeAvailable || _res.metersCopyBuf == null) {
      return TunnerEngineMetersSnapshot(
        sequence: 0,
        processedFrames: 0,
        callbackCount: 0,
        commandQueueDropped: 0,
        captureOverruns: 0,
        masterPeakL: 0.0,
        masterPeakR: 0.0,
        masterRmsL: 0.0,
        masterRmsR: 0.0,
        masterPeakDbL: -120.0,
        masterPeakDbR: -120.0,
        limiterGainReductionDb: 0.0,
        trackPeaks: List<double>.filled(kTunnerEngineMaxTracks, 0.0),
        busPeaks: List<double>.filled(kTunnerEngineMaxBuses, 0.0),
      );
    }
    final buf = _res.metersCopyBuf!;
    _readMetersFn(_res.enginePtr, buf);
    return TunnerEngineMetersSnapshot.fromStruct(buf.ref);
  }

  DecodedAudioResult? decodeAudioMemory(Uint8List bytes) {
    if (!isNativeAvailable || bytes.isEmpty) return null;
    final dataPtr = calloc<Uint8>(bytes.length);
    for (int i = 0; i < bytes.length; i++) {
      dataPtr[i] = bytes[i];
    }
    final outLeftPtr = calloc<Pointer<Float>>();
    final outRightPtr = calloc<Pointer<Float>>();
    final outFrameCountPtr = calloc<Uint32>();
    final outSampleRatePtr = calloc<Uint32>();

    try {
      final res = _decodeMemoryFn(
        dataPtr,
        bytes.length,
        outLeftPtr,
        outRightPtr,
        outFrameCountPtr,
        outSampleRatePtr,
      );
      if (res != 0) return null;

      final frameCount = outFrameCountPtr.value;
      final sampleRate = outSampleRatePtr.value;
      final leftPtr = outLeftPtr.value;
      final rightPtr = outRightPtr.value;

      if (frameCount == 0 || leftPtr == nullptr || rightPtr == nullptr) {
        if (leftPtr != nullptr) _freeBufferFn(leftPtr);
        if (rightPtr != nullptr) _freeBufferFn(rightPtr);
        return null;
      }

      final leftList = Float32List(frameCount);
      final rightList = Float32List(frameCount);
      for (int i = 0; i < frameCount; i++) {
        leftList[i] = leftPtr[i];
        rightList[i] = rightPtr[i];
      }

      _freeBufferFn(leftPtr);
      _freeBufferFn(rightPtr);

      return DecodedAudioResult(
        left: leftList,
        right: rightList,
        sampleRate: sampleRate,
        channels: 2,
      );
    } finally {
      calloc.free(dataPtr);
      calloc.free(outLeftPtr);
      calloc.free(outRightPtr);
      calloc.free(outFrameCountPtr);
      calloc.free(outSampleRatePtr);
    }
  }

  DecodedAudioResult? decodeAudioFile(String filePath) {
    if (!isNativeAvailable || filePath.isEmpty) return null;
    final pathPtr = filePath.toNativeUtf8();
    final outLeftPtr = calloc<Pointer<Float>>();
    final outRightPtr = calloc<Pointer<Float>>();
    final outFrameCountPtr = calloc<Uint32>();
    final outSampleRatePtr = calloc<Uint32>();

    try {
      final res = _decodeFileFn(
        pathPtr,
        outLeftPtr,
        outRightPtr,
        outFrameCountPtr,
        outSampleRatePtr,
      );
      if (res != 0) return null;

      final frameCount = outFrameCountPtr.value;
      final sampleRate = outSampleRatePtr.value;
      final leftPtr = outLeftPtr.value;
      final rightPtr = outRightPtr.value;

      if (frameCount == 0 || leftPtr == nullptr || rightPtr == nullptr) {
        if (leftPtr != nullptr) _freeBufferFn(leftPtr);
        if (rightPtr != nullptr) _freeBufferFn(rightPtr);
        return null;
      }

      final leftList = Float32List(frameCount);
      final rightList = Float32List(frameCount);
      for (int i = 0; i < frameCount; i++) {
        leftList[i] = leftPtr[i];
        rightList[i] = rightPtr[i];
      }

      _freeBufferFn(leftPtr);
      _freeBufferFn(rightPtr);

      return DecodedAudioResult(
        left: leftList,
        right: rightList,
        sampleRate: sampleRate,
        channels: 2,
      );
    } finally {
      calloc.free(pathPtr);
      calloc.free(outLeftPtr);
      calloc.free(outRightPtr);
      calloc.free(outFrameCountPtr);
      calloc.free(outSampleRatePtr);
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _isNativeAvailable = false;
    _finalizer.detach(this);
    _res.release();
  }

  int _enqueue(
    int type,
    int targetId,
    int auxId,
    int valueU1,
    double valueF1,
    double valueF2,
  ) {
    if (!isNativeAvailable || targetId < 0 || auxId < 0) {
      return -1;
    }
    return _enqueueScalarFn(
      _res.enginePtr,
      type,
      targetId,
      auxId,
      valueU1,
      valueF1,
      valueF2,
    );
  }

  Pointer<Float> _ensureScratchLeft(int frames) {
    if (_res.scratchLeft == null || _res.scratchLeftCap < frames) {
      if (_res.scratchLeft != null) calloc.free(_res.scratchLeft!);
      _res.scratchLeft = calloc<Float>(frames);
      _res.scratchLeftCap = frames;
    }
    return _res.scratchLeft!;
  }

  Pointer<Float> _ensureScratchRight(int frames) {
    if (_res.scratchRight == null || _res.scratchRightCap < frames) {
      if (_res.scratchRight != null) calloc.free(_res.scratchRight!);
      _res.scratchRight = calloc<Float>(frames);
      _res.scratchRightCap = frames;
    }
    return _res.scratchRight!;
  }

  Pointer<Float> _ensureScratchCapLeft(int frames) {
    if (_res.scratchCapLeft == null || _res.scratchCapLeftCap < frames) {
      if (_res.scratchCapLeft != null) calloc.free(_res.scratchCapLeft!);
      _res.scratchCapLeft = calloc<Float>(frames);
      _res.scratchCapLeftCap = frames;
    }
    return _res.scratchCapLeft!;
  }

  Pointer<Float> _ensureScratchCapRight(int frames) {
    if (_res.scratchCapRight == null || _res.scratchCapRightCap < frames) {
      if (_res.scratchCapRight != null) calloc.free(_res.scratchCapRight!);
      _res.scratchCapRight = calloc<Float>(frames);
      _res.scratchCapRightCap = frames;
    }
    return _res.scratchCapRight!;
  }

  Pointer<Float> _ensureScratchInterleavedIn(int samples) {
    if (_res.scratchInterleavedIn == null ||
        _res.scratchInterleavedInCap < samples) {
      if (_res.scratchInterleavedIn != null) {
        calloc.free(_res.scratchInterleavedIn!);
      }
      _res.scratchInterleavedIn = calloc<Float>(samples);
      _res.scratchInterleavedInCap = samples;
    }
    return _res.scratchInterleavedIn!;
  }

  Pointer<Float> _ensureScratchInterleavedOut(int samples) {
    if (_res.scratchInterleavedOut == null ||
        _res.scratchInterleavedOutCap < samples) {
      if (_res.scratchInterleavedOut != null) {
        calloc.free(_res.scratchInterleavedOut!);
      }
      _res.scratchInterleavedOut = calloc<Float>(samples);
      _res.scratchInterleavedOutCap = samples;
    }
    return _res.scratchInterleavedOut!;
  }
}
