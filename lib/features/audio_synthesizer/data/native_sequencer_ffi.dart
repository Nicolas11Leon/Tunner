@DefaultAsset(
  'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart',
)
library;

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../../core/domain/theory/tempo_map.dart';
import '../domain/i_sample_accurate_sequencer.dart';
import 'native_audio_engine_ffi.dart';

/// Capacidades estaticas sincronizadas con `native/engine/tunner_sequencer.h`.
const int kTunnerSeqMaxTempoEvents = 256;
const int kTunnerSeqMaxNoteEvents = 4096;

final class TunnerSeqTempoEventStruct extends Struct {
  @Uint64()
  external int tick;

  @Double()
  external double quarterBpm;

  @Uint32()
  external int curve;

  @Uint32()
  external int reserved;
}

final class TunnerSeqNoteEventStruct extends Struct {
  @Uint64()
  external int startTick;

  @Uint64()
  external int durationTicks;

  @Uint8()
  external int midiNote;

  @Uint8()
  external int velocity;

  @Uint8()
  external int channel;

  @Uint8()
  external int reserved;

  @Float()
  external double gain;
}

final class TunnerSeqEmittedEventStruct extends Struct {
  @Uint64()
  external int samplePosition;

  @Uint64()
  external int tick;

  @Double()
  external double expectedSample;

  @Double()
  external double bpm;

  @Uint32()
  external int eventType;

  @Uint32()
  external int measureIndex;

  @Uint32()
  external int beatIndex;

  @Uint8()
  external int midiNote;

  @Uint8()
  external int velocity;

  @Uint8()
  external int isDownbeat;

  @Uint8()
  external int reserved;
}

final class TunnerSeqTransportSnapshotStruct extends Struct {
  @Uint64()
  external int sequence;

  @Uint64()
  external int samplePosition;

  @Uint64()
  external int totalScoreTicks;

  @Double()
  external double currentTick;

  @Double()
  external double currentBpm;

  @Double()
  external double beatPhase;

  @Uint32()
  external int state;

  @Uint32()
  external int metronomeEnabled;

  @Uint32()
  external int scoreEnabled;

  @Uint32()
  external int loopEnabled;

  @Uint64()
  external int loopStartTick;

  @Uint64()
  external int loopEndTick;

  @Uint32()
  external int meterNumerator;

  @Uint32()
  external int meterDenominator;

  @Uint32()
  external int currentMeasure;

  @Uint32()
  external int currentBeat;

  @Uint64()
  external int loopCount;

  @Uint64()
  external int emittedEventCount;

  @Uint64()
  external int eventRingDropped;

  @Uint64()
  external int cmdQueueDropped;
}

@Native<Pointer<Void> Function(Uint32)>(symbol: 'tunner_sequencer_create')
external Pointer<Void> _nativeSeqCreate(int sampleRate);

@Native<Void Function(Pointer<Void>)>(symbol: 'tunner_sequencer_destroy')
external void _nativeSeqDestroy(Pointer<Void> seq);

@Native<
  Int32 Function(Pointer<Void>, Pointer<TunnerSeqTempoEventStruct>, Uint32)
>(symbol: 'tunner_sequencer_set_tempo_map')
external int _nativeSeqSetTempoMap(
  Pointer<Void> seq,
  Pointer<TunnerSeqTempoEventStruct> events,
  int eventCount,
);

@Native<
  Int32 Function(
    Pointer<Void>,
    Pointer<TunnerSeqNoteEventStruct>,
    Uint32,
    Uint64,
  )
>(symbol: 'tunner_sequencer_set_score_notes')
external int _nativeSeqSetScoreNotes(
  Pointer<Void> seq,
  Pointer<TunnerSeqNoteEventStruct> notes,
  int noteCount,
  int totalTicks,
);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sequencer_play')
external int _nativeSeqPlay(Pointer<Void> seq);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sequencer_pause')
external int _nativeSeqPause(Pointer<Void> seq);

@Native<Int32 Function(Pointer<Void>)>(symbol: 'tunner_sequencer_stop')
external int _nativeSeqStop(Pointer<Void> seq);

@Native<Int32 Function(Pointer<Void>, Uint64)>(
  symbol: 'tunner_sequencer_seek_tick',
)
external int _nativeSeqSeekTick(Pointer<Void> seq, int tick);

@Native<Int32 Function(Pointer<Void>, Uint64)>(
  symbol: 'tunner_sequencer_seek_sample',
)
external int _nativeSeqSeekSample(Pointer<Void> seq, int samplePos);

@Native<Int32 Function(Pointer<Void>, Double)>(
  symbol: 'tunner_sequencer_set_bpm',
)
external int _nativeSeqSetBpm(Pointer<Void> seq, double bpm);

@Native<Int32 Function(Pointer<Void>)>(
  symbol: 'tunner_sequencer_clear_bpm_override',
)
external int _nativeSeqClearBpmOverride(Pointer<Void> seq);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint32)>(
  symbol: 'tunner_sequencer_set_meter',
)
external int _nativeSeqSetMeter(
  Pointer<Void> seq,
  int numerator,
  int denominator,
);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sequencer_set_metronome_enabled',
)
external int _nativeSeqSetMetronomeEnabled(Pointer<Void> seq, int enabled);

@Native<Int32 Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sequencer_set_score_enabled',
)
external int _nativeSeqSetScoreEnabled(Pointer<Void> seq, int enabled);

@Native<Int32 Function(Pointer<Void>, Double)>(
  symbol: 'tunner_sequencer_set_metronome_gain',
)
external int _nativeSeqSetMetronomeGain(Pointer<Void> seq, double linearGain);

@Native<Int32 Function(Pointer<Void>, Double)>(
  symbol: 'tunner_sequencer_set_score_gain',
)
external int _nativeSeqSetScoreGain(Pointer<Void> seq, double linearGain);

@Native<Int32 Function(Pointer<Void>, Uint32, Uint64, Uint64)>(
  symbol: 'tunner_sequencer_set_loop',
)
external int _nativeSeqSetLoop(
  Pointer<Void> seq,
  int enabled,
  int startTick,
  int endTick,
);

@Native<Int32 Function(Pointer<Void>, Uint32, Double)>(
  symbol: 'tunner_sequencer_trigger_click',
)
external int _nativeSeqTriggerClick(
  Pointer<Void> seq,
  int isDownbeat,
  double linearGain,
);

@Native<Void Function(Pointer<Void>, Uint32)>(
  symbol: 'tunner_sequencer_process_block',
)
external void _nativeSeqProcessBlock(Pointer<Void> seq, int frameCount);

@Native<
  Int32 Function(Pointer<Void>, Pointer<TunnerSeqTransportSnapshotStruct>)
>(symbol: 'tunner_sequencer_read_snapshot')
external int _nativeSeqReadSnapshot(
  Pointer<Void> seq,
  Pointer<TunnerSeqTransportSnapshotStruct> outSnapshot,
);

@Native<
  Int32 Function(Pointer<Void>, Pointer<TunnerSeqEmittedEventStruct>, Uint32)
>(symbol: 'tunner_sequencer_drain_events')
external int _nativeSeqDrainEvents(
  Pointer<Void> seq,
  Pointer<TunnerSeqEmittedEventStruct> outEvents,
  int maxEvents,
);

typedef _SeqCreateC = Pointer<Void> Function(Uint32);
typedef _SeqCreateDart = Pointer<Void> Function(int);
typedef _SeqDestroyC = Void Function(Pointer<Void>);
typedef _SeqDestroyDart = void Function(Pointer<Void>);
typedef _SeqSetTempoMapC =
    Int32 Function(Pointer<Void>, Pointer<TunnerSeqTempoEventStruct>, Uint32);
typedef _SeqSetTempoMapDart =
    int Function(Pointer<Void>, Pointer<TunnerSeqTempoEventStruct>, int);
typedef _SeqSetScoreNotesC =
    Int32 Function(
      Pointer<Void>,
      Pointer<TunnerSeqNoteEventStruct>,
      Uint32,
      Uint64,
    );
typedef _SeqSetScoreNotesDart =
    int Function(Pointer<Void>, Pointer<TunnerSeqNoteEventStruct>, int, int);
typedef _SeqVoidCmdC = Int32 Function(Pointer<Void>);
typedef _SeqVoidCmdDart = int Function(Pointer<Void>);
typedef _SeqU64CmdC = Int32 Function(Pointer<Void>, Uint64);
typedef _SeqU64CmdDart = int Function(Pointer<Void>, int);
typedef _SeqDoubleCmdC = Int32 Function(Pointer<Void>, Double);
typedef _SeqDoubleCmdDart = int Function(Pointer<Void>, double);
typedef _SeqU32CmdC = Int32 Function(Pointer<Void>, Uint32);
typedef _SeqU32CmdDart = int Function(Pointer<Void>, int);
typedef _SeqSetMeterC = Int32 Function(Pointer<Void>, Uint32, Uint32);
typedef _SeqSetMeterDart = int Function(Pointer<Void>, int, int);
typedef _SeqSetLoopC = Int32 Function(Pointer<Void>, Uint32, Uint64, Uint64);
typedef _SeqSetLoopDart = int Function(Pointer<Void>, int, int, int);
typedef _SeqTriggerClickC = Int32 Function(Pointer<Void>, Uint32, Double);
typedef _SeqTriggerClickDart = int Function(Pointer<Void>, int, double);
typedef _SeqProcessBlockC = Void Function(Pointer<Void>, Uint32);
typedef _SeqProcessBlockDart = void Function(Pointer<Void>, int);
typedef _SeqReadSnapC =
    Int32 Function(Pointer<Void>, Pointer<TunnerSeqTransportSnapshotStruct>);
typedef _SeqReadSnapDart =
    int Function(Pointer<Void>, Pointer<TunnerSeqTransportSnapshotStruct>);
typedef _SeqDrainEventsC =
    Int32 Function(Pointer<Void>, Pointer<TunnerSeqEmittedEventStruct>, Uint32);
typedef _SeqDrainEventsDart =
    int Function(Pointer<Void>, Pointer<TunnerSeqEmittedEventStruct>, int);

class _NativeSequencerResources {
  Pointer<Void> seqPtr = nullptr;
  bool ownsPointer = false;
  _SeqDestroyDart? destroyFn;
  Pointer<TunnerSeqTransportSnapshotStruct>? snapshotBuf;
  Pointer<TunnerSeqTempoEventStruct>? tempoStaging;
  int tempoStagingCap = 0;
  Pointer<TunnerSeqNoteEventStruct>? noteStaging;
  int noteStagingCap = 0;
  Pointer<TunnerSeqEmittedEventStruct>? eventDrainBuf;
  int eventDrainCap = 0;

  void release() {
    if (ownsPointer && seqPtr != nullptr && destroyFn != null) {
      destroyFn!(seqPtr);
    }
    seqPtr = nullptr;
    ownsPointer = false;
    if (snapshotBuf != null) {
      calloc.free(snapshotBuf!);
      snapshotBuf = null;
    }
    if (tempoStaging != null) {
      calloc.free(tempoStaging!);
      tempoStaging = null;
      tempoStagingCap = 0;
    }
    if (noteStaging != null) {
      calloc.free(noteStaging!);
      noteStaging = null;
      noteStagingCap = 0;
    }
    if (eventDrainBuf != null) {
      calloc.free(eventDrainBuf!);
      eventDrainBuf = null;
      eventDrainCap = 0;
    }
  }
}

/// Wrapper FFI del secuenciador sample-accurate y metronomo en el grafo `miniaudio`
/// (`libtunner_audio_engine`).
class NativeSequencerFfi implements ISampleAccurateSequencer {
  static final Finalizer<_NativeSequencerResources> _finalizer =
      Finalizer<_NativeSequencerResources>((res) => res.release());

  @override
  final int sampleRate;
  final _NativeSequencerResources _res = _NativeSequencerResources();

  bool _isAvailable = false;
  bool _isDisposed = false;

  late final _SeqSetTempoMapDart _setTempoMapFn;
  late final _SeqSetScoreNotesDart _setScoreNotesFn;
  late final _SeqVoidCmdDart _playFn;
  late final _SeqVoidCmdDart _pauseFn;
  late final _SeqVoidCmdDart _stopFn;
  late final _SeqU64CmdDart _seekTickFn;
  late final _SeqU64CmdDart _seekSampleFn;
  late final _SeqDoubleCmdDart _setBpmFn;
  late final _SeqVoidCmdDart _clearBpmOverrideFn;
  late final _SeqSetMeterDart _setMeterFn;
  late final _SeqU32CmdDart _setMetronomeEnabledFn;
  late final _SeqU32CmdDart _setScoreEnabledFn;
  late final _SeqDoubleCmdDart _setMetronomeGainFn;
  late final _SeqDoubleCmdDart _setScoreGainFn;
  late final _SeqSetLoopDart _setLoopFn;
  late final _SeqTriggerClickDart _triggerClickFn;
  late final _SeqProcessBlockDart _processBlockFn;
  late final _SeqReadSnapDart _readSnapshotFn;
  late final _SeqDrainEventsDart _drainEventsFn;

  /// Conecta el secuenciador nativo embebido en [engine] y opcionalmente vincula
  /// [metronomeTrackIndex] (`TUNNER_SOURCE_METRONOME`) y [scoreTrackIndex] (`TUNNER_SOURCE_SEQUENCER`).
  NativeSequencerFfi.attach(
    NativeAudioEngineFfi engine, {
    int metronomeTrackIndex = 1,
    int scoreTrackIndex = 0,
    bool autoAttachTracks = true,
  }) : sampleRate = engine.sampleRate {
    _finalizer.attach(this, _res, detach: this);
    if (!engine.isNativeAvailable) return;
    final ptr = engine.sequencerPointer;
    if (ptr == nullptr) return;

    _bindFunctions(engine.customDynamicLibrary);
    _res.seqPtr = ptr;
    _res.ownsPointer = false;
    _res.snapshotBuf = calloc<TunnerSeqTransportSnapshotStruct>();
    _isAvailable = true;

    if (autoAttachTracks) {
      if (scoreTrackIndex >= 0 && scoreTrackIndex < engine.maxTracks) {
        engine.setTrackSourceType(scoreTrackIndex, TunnerSourceType.sequencer);
      }
      if (metronomeTrackIndex >= 0 && metronomeTrackIndex < engine.maxTracks) {
        engine.setTrackSourceType(
          metronomeTrackIndex,
          TunnerSourceType.metronome,
        );
      }
    }
  }

  /// Crea una instancia autonoma de `TunnerSequencer` para pruebas unitarias directas.
  NativeSequencerFfi.standalone({
    this.sampleRate = 48000,
    String? customLibraryPath,
  }) {
    _finalizer.attach(this, _res, detach: this);
    try {
      DynamicLibrary? dylib;
      final _SeqCreateDart createFn;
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
        dylib = DynamicLibrary.open(file.path);
        createFn = dylib.lookupFunction<_SeqCreateC, _SeqCreateDart>(
          'tunner_sequencer_create',
        );
        _res.destroyFn = dylib.lookupFunction<_SeqDestroyC, _SeqDestroyDart>(
          'tunner_sequencer_destroy',
        );
      } else {
        createFn = _nativeSeqCreate;
        _res.destroyFn = _nativeSeqDestroy;
      }

      _bindFunctions(dylib);
      final ptr = createFn(sampleRate);
      if (ptr == nullptr) {
        throw StateError('No se pudo asignar TunnerSequencer nativo.');
      }
      _res.seqPtr = ptr;
      _res.ownsPointer = true;
      _res.snapshotBuf = calloc<TunnerSeqTransportSnapshotStruct>();
      _isAvailable = true;
    } catch (_) {
      _isAvailable = false;
      _res.release();
    }
  }

  void _bindFunctions(DynamicLibrary? dylib) {
    if (dylib != null) {
      _setTempoMapFn = dylib
          .lookupFunction<_SeqSetTempoMapC, _SeqSetTempoMapDart>(
            'tunner_sequencer_set_tempo_map',
          );
      _setScoreNotesFn = dylib
          .lookupFunction<_SeqSetScoreNotesC, _SeqSetScoreNotesDart>(
            'tunner_sequencer_set_score_notes',
          );
      _playFn = dylib.lookupFunction<_SeqVoidCmdC, _SeqVoidCmdDart>(
        'tunner_sequencer_play',
      );
      _pauseFn = dylib.lookupFunction<_SeqVoidCmdC, _SeqVoidCmdDart>(
        'tunner_sequencer_pause',
      );
      _stopFn = dylib.lookupFunction<_SeqVoidCmdC, _SeqVoidCmdDart>(
        'tunner_sequencer_stop',
      );
      _seekTickFn = dylib.lookupFunction<_SeqU64CmdC, _SeqU64CmdDart>(
        'tunner_sequencer_seek_tick',
      );
      _seekSampleFn = dylib.lookupFunction<_SeqU64CmdC, _SeqU64CmdDart>(
        'tunner_sequencer_seek_sample',
      );
      _setBpmFn = dylib.lookupFunction<_SeqDoubleCmdC, _SeqDoubleCmdDart>(
        'tunner_sequencer_set_bpm',
      );
      _clearBpmOverrideFn = dylib.lookupFunction<_SeqVoidCmdC, _SeqVoidCmdDart>(
        'tunner_sequencer_clear_bpm_override',
      );
      _setMeterFn = dylib.lookupFunction<_SeqSetMeterC, _SeqSetMeterDart>(
        'tunner_sequencer_set_meter',
      );
      _setMetronomeEnabledFn = dylib
          .lookupFunction<_SeqU32CmdC, _SeqU32CmdDart>(
            'tunner_sequencer_set_metronome_enabled',
          );
      _setScoreEnabledFn = dylib.lookupFunction<_SeqU32CmdC, _SeqU32CmdDart>(
        'tunner_sequencer_set_score_enabled',
      );
      _setMetronomeGainFn = dylib
          .lookupFunction<_SeqDoubleCmdC, _SeqDoubleCmdDart>(
            'tunner_sequencer_set_metronome_gain',
          );
      _setScoreGainFn = dylib.lookupFunction<_SeqDoubleCmdC, _SeqDoubleCmdDart>(
        'tunner_sequencer_set_score_gain',
      );
      _setLoopFn = dylib.lookupFunction<_SeqSetLoopC, _SeqSetLoopDart>(
        'tunner_sequencer_set_loop',
      );
      _triggerClickFn = dylib
          .lookupFunction<_SeqTriggerClickC, _SeqTriggerClickDart>(
            'tunner_sequencer_trigger_click',
          );
      _processBlockFn = dylib
          .lookupFunction<_SeqProcessBlockC, _SeqProcessBlockDart>(
            'tunner_sequencer_process_block',
          );
      _readSnapshotFn = dylib.lookupFunction<_SeqReadSnapC, _SeqReadSnapDart>(
        'tunner_sequencer_read_snapshot',
      );
      _drainEventsFn = dylib
          .lookupFunction<_SeqDrainEventsC, _SeqDrainEventsDart>(
            'tunner_sequencer_drain_events',
          );
    } else {
      _setTempoMapFn = _nativeSeqSetTempoMap;
      _setScoreNotesFn = _nativeSeqSetScoreNotes;
      _playFn = _nativeSeqPlay;
      _pauseFn = _nativeSeqPause;
      _stopFn = _nativeSeqStop;
      _seekTickFn = _nativeSeqSeekTick;
      _seekSampleFn = _nativeSeqSeekSample;
      _setBpmFn = _nativeSeqSetBpm;
      _clearBpmOverrideFn = _nativeSeqClearBpmOverride;
      _setMeterFn = _nativeSeqSetMeter;
      _setMetronomeEnabledFn = _nativeSeqSetMetronomeEnabled;
      _setScoreEnabledFn = _nativeSeqSetScoreEnabled;
      _setMetronomeGainFn = _nativeSeqSetMetronomeGain;
      _setScoreGainFn = _nativeSeqSetScoreGain;
      _setLoopFn = _nativeSeqSetLoop;
      _triggerClickFn = _nativeSeqTriggerClick;
      _processBlockFn = _nativeSeqProcessBlock;
      _readSnapshotFn = _nativeSeqReadSnapshot;
      _drainEventsFn = _nativeSeqDrainEvents;
    }
  }

  @override
  bool get isAvailable => _isAvailable && !_isDisposed;

  @override
  int setTempoMap(TempoMap tempoMap) {
    if (!isAvailable) return -1;
    final events = tempoMap.events;
    if (events.isEmpty || events.length > kTunnerSeqMaxTempoEvents) {
      return -1;
    }
    final buf = _ensureTempoStaging(events.length);
    for (int i = 0; i < events.length; i++) {
      final ev = events[i];
      buf[i].tick = ev.tick;
      buf[i].quarterBpm = ev.quarterBpm;
      buf[i].curve = ev.curve == TempoCurveType.linear ? 1 : 0;
      buf[i].reserved = 0;
    }
    return _setTempoMapFn(_res.seqPtr, buf, events.length);
  }

  @override
  int setScoreNotes(List<SequencerNoteEvent> notes, {int totalTicks = 0}) {
    if (!isAvailable || notes.length > kTunnerSeqMaxNoteEvents) return -1;
    if (notes.isEmpty) {
      return _setScoreNotesFn(_res.seqPtr, nullptr, 0, totalTicks);
    }
    final buf = _ensureNoteStaging(notes.length);
    for (int i = 0; i < notes.length; i++) {
      final n = notes[i];
      buf[i].startTick = n.startTick;
      buf[i].durationTicks = n.durationTicks;
      buf[i].midiNote = n.midiNote.clamp(0, 127);
      buf[i].velocity = n.velocity.clamp(0, 127);
      buf[i].channel = n.channel.clamp(0, 15);
      buf[i].reserved = 0;
      buf[i].gain = n.gain;
    }
    return _setScoreNotesFn(_res.seqPtr, buf, notes.length, totalTicks);
  }

  @override
  int play() => isAvailable ? _playFn(_res.seqPtr) : -1;

  @override
  int pause() => isAvailable ? _pauseFn(_res.seqPtr) : -1;

  @override
  int stop() => isAvailable ? _stopFn(_res.seqPtr) : -1;

  @override
  int seekToTick(int tick) =>
      isAvailable && tick >= 0 ? _seekTickFn(_res.seqPtr, tick) : -1;

  @override
  int seekToSample(int samplePosition) => isAvailable && samplePosition >= 0
      ? _seekSampleFn(_res.seqPtr, samplePosition)
      : -1;

  @override
  int setBpm(double bpm) => isAvailable ? _setBpmFn(_res.seqPtr, bpm) : -1;

  @override
  int clearBpmOverride() => isAvailable ? _clearBpmOverrideFn(_res.seqPtr) : -1;

  @override
  int setMeter(int numerator, int denominator) =>
      isAvailable ? _setMeterFn(_res.seqPtr, numerator, denominator) : -1;

  @override
  int setMetronomeEnabled(bool enabled) =>
      isAvailable ? _setMetronomeEnabledFn(_res.seqPtr, enabled ? 1 : 0) : -1;

  @override
  int setScoreEnabled(bool enabled) =>
      isAvailable ? _setScoreEnabledFn(_res.seqPtr, enabled ? 1 : 0) : -1;

  @override
  int setMetronomeGain(double linearGain) =>
      isAvailable ? _setMetronomeGainFn(_res.seqPtr, linearGain) : -1;

  @override
  int setScoreGain(double linearGain) =>
      isAvailable ? _setScoreGainFn(_res.seqPtr, linearGain) : -1;

  @override
  int setLoop({required bool enabled, int startTick = 0, int endTick = 0}) {
    if (!isAvailable || startTick < 0 || endTick < 0) return -1;
    return _setLoopFn(_res.seqPtr, enabled ? 1 : 0, startTick, endTick);
  }

  /// Dispara de forma inmediata un clic woodblock en el grafo nativo sin requerir
  /// que el transporte del secuenciador este en reproduccion continua.
  int triggerClick({required bool isDownbeat, double gain = 1.0}) {
    if (!isAvailable) return -1;
    return _triggerClickFn(
      _res.seqPtr,
      isDownbeat ? 1 : 0,
      gain.clamp(0.0, 2.0),
    );
  }

  /// Ejecuta un bloque directamente en modo standalone (si no esta acoplado al render del motor).
  void processStandaloneBlock(int frameCount) {
    if (!isAvailable || frameCount <= 0) return;
    _processBlockFn(_res.seqPtr, frameCount);
  }

  @override
  SequencerTransportSnapshot readSnapshot() {
    if (!isAvailable || _res.snapshotBuf == null) {
      return const SequencerTransportSnapshot(
        sequence: 0,
        samplePosition: 0,
        totalScoreTicks: 0,
        currentTick: 0.0,
        currentBpm: 120.0,
        beatPhase: 0.0,
        state: SequencerTransportState.stopped,
        metronomeEnabled: true,
        scoreEnabled: true,
        loopEnabled: false,
        loopStartTick: 0,
        loopEndTick: 0,
        meterNumerator: 4,
        meterDenominator: 4,
        currentMeasure: 0,
        currentBeat: 0,
        loopCount: 0,
        emittedEventCount: 0,
        eventRingDropped: 0,
        cmdQueueDropped: 0,
      );
    }

    final buf = _res.snapshotBuf!;
    _readSnapshotFn(_res.seqPtr, buf);
    final s = buf.ref;
    return SequencerTransportSnapshot(
      sequence: s.sequence,
      samplePosition: s.samplePosition,
      totalScoreTicks: s.totalScoreTicks,
      currentTick: s.currentTick,
      currentBpm: s.currentBpm,
      beatPhase: s.beatPhase,
      state: _decodeState(s.state),
      metronomeEnabled: s.metronomeEnabled != 0,
      scoreEnabled: s.scoreEnabled != 0,
      loopEnabled: s.loopEnabled != 0,
      loopStartTick: s.loopStartTick,
      loopEndTick: s.loopEndTick,
      meterNumerator: s.meterNumerator,
      meterDenominator: s.meterDenominator,
      currentMeasure: s.currentMeasure,
      currentBeat: s.currentBeat,
      loopCount: s.loopCount,
      emittedEventCount: s.emittedEventCount,
      eventRingDropped: s.eventRingDropped,
      cmdQueueDropped: s.cmdQueueDropped,
    );
  }

  @override
  List<SequencerEmittedEvent> drainEmittedEvents({int maxEvents = 512}) {
    if (!isAvailable || maxEvents <= 0) return const [];
    final buf = _ensureEventDrainBuf(maxEvents);
    final count = _drainEventsFn(_res.seqPtr, buf, maxEvents);
    if (count <= 0) return const [];

    return List<SequencerEmittedEvent>.generate(count, (i) {
      final ev = buf[i];
      return SequencerEmittedEvent(
        samplePosition: ev.samplePosition,
        tick: ev.tick,
        expectedSample: ev.expectedSample,
        bpm: ev.bpm,
        type: _decodeEventType(ev.eventType),
        measureIndex: ev.measureIndex,
        beatIndex: ev.beatIndex,
        midiNote: ev.midiNote,
        velocity: ev.velocity,
        isDownbeat: ev.isDownbeat != 0,
      );
    }, growable: false);
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _isAvailable = false;
    _finalizer.detach(this);
    _res.release();
  }

  static SequencerTransportState _decodeState(int raw) {
    switch (raw) {
      case 1:
        return SequencerTransportState.playing;
      case 2:
        return SequencerTransportState.paused;
      case 0:
      default:
        return SequencerTransportState.stopped;
    }
  }

  static SequencerEventType _decodeEventType(int raw) {
    switch (raw) {
      case 1:
        return SequencerEventType.metronomeBeat;
      case 2:
        return SequencerEventType.metronomeDownbeat;
      case 3:
        return SequencerEventType.noteOn;
      case 4:
        return SequencerEventType.noteOff;
      case 5:
        return SequencerEventType.loopWrap;
      case 6:
        return SequencerEventType.endOfScore;
      case 0:
      default:
        return SequencerEventType.none;
    }
  }

  Pointer<TunnerSeqTempoEventStruct> _ensureTempoStaging(int count) {
    if (_res.tempoStaging == null || _res.tempoStagingCap < count) {
      if (_res.tempoStaging != null) calloc.free(_res.tempoStaging!);
      _res.tempoStaging = calloc<TunnerSeqTempoEventStruct>(count);
      _res.tempoStagingCap = count;
    }
    return _res.tempoStaging!;
  }

  Pointer<TunnerSeqNoteEventStruct> _ensureNoteStaging(int count) {
    if (_res.noteStaging == null || _res.noteStagingCap < count) {
      if (_res.noteStaging != null) calloc.free(_res.noteStaging!);
      _res.noteStaging = calloc<TunnerSeqNoteEventStruct>(count);
      _res.noteStagingCap = count;
    }
    return _res.noteStaging!;
  }

  Pointer<TunnerSeqEmittedEventStruct> _ensureEventDrainBuf(int count) {
    if (_res.eventDrainBuf == null || _res.eventDrainCap < count) {
      if (_res.eventDrainBuf != null) calloc.free(_res.eventDrainBuf!);
      _res.eventDrainBuf = calloc<TunnerSeqEmittedEventStruct>(count);
      _res.eventDrainCap = count;
    }
    return _res.eventDrainBuf!;
  }
}
