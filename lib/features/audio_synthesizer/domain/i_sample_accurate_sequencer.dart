import '../../../core/domain/theory/tempo_map.dart';

/// Estado del transporte unificado del secuenciador y metronomo.
enum SequencerTransportState { stopped, playing, paused }

/// Tipo de evento emitido de forma determinista desde el hilo de audio.
enum SequencerEventType {
  none,
  metronomeBeat,
  metronomeDownbeat,
  noteOn,
  noteOff,
  loopWrap,
  endOfScore,
}

/// Evento inmutable de nota programado en ticks absolutos PPQ = 960.
class SequencerNoteEvent {
  final int startTick;
  final int durationTicks;
  final int midiNote;
  final int velocity;
  final int channel;
  final double gain;

  const SequencerNoteEvent({
    required this.startTick,
    required this.durationTicks,
    required this.midiNote,
    this.velocity = 96,
    this.channel = 0,
    this.gain = 1.0,
  });
}

/// Evento emitido desde el anillo lock-free C -> Dart con marca exacta de muestra.
class SequencerEmittedEvent {
  final int samplePosition;
  final int tick;
  final double expectedSample;
  final double bpm;
  final SequencerEventType type;
  final int measureIndex;
  final int beatIndex;
  final int midiNote;
  final int velocity;
  final bool isDownbeat;

  const SequencerEmittedEvent({
    required this.samplePosition,
    required this.tick,
    required this.expectedSample,
    required this.bpm,
    required this.type,
    required this.measureIndex,
    required this.beatIndex,
    required this.midiNote,
    required this.velocity,
    required this.isDownbeat,
  });
}

/// Instantanea atomica del estado de transporte del secuenciador nativo.
class SequencerTransportSnapshot {
  final int sequence;
  final int samplePosition;
  final int totalScoreTicks;
  final double currentTick;
  final double currentBpm;
  final double beatPhase;
  final SequencerTransportState state;
  final bool metronomeEnabled;
  final bool scoreEnabled;
  final bool loopEnabled;
  final int loopStartTick;
  final int loopEndTick;
  final int meterNumerator;
  final int meterDenominator;
  final int currentMeasure;
  final int currentBeat;
  final int loopCount;
  final int emittedEventCount;
  final int eventRingDropped;
  final int cmdQueueDropped;

  const SequencerTransportSnapshot({
    required this.sequence,
    required this.samplePosition,
    required this.totalScoreTicks,
    required this.currentTick,
    required this.currentBpm,
    required this.beatPhase,
    required this.state,
    required this.metronomeEnabled,
    required this.scoreEnabled,
    required this.loopEnabled,
    required this.loopStartTick,
    required this.loopEndTick,
    required this.meterNumerator,
    required this.meterDenominator,
    required this.currentMeasure,
    required this.currentBeat,
    required this.loopCount,
    required this.emittedEventCount,
    required this.eventRingDropped,
    required this.cmdQueueDropped,
  });
}

/// Contrato de dominio puro para el secuenciador sample-accurate y metronomo en el grafo de audio.
abstract class ISampleAccurateSequencer {
  int get sampleRate;
  bool get isAvailable;

  int setTempoMap(TempoMap tempoMap);
  int setScoreNotes(List<SequencerNoteEvent> notes, {int totalTicks = 0});

  int setBpm(double bpm);
  int clearBpmOverride();
  int setMeter(int numerator, int denominator);

  int setMetronomeEnabled(bool enabled);
  int setScoreEnabled(bool enabled);
  int setMetronomeGain(double linearGain);
  int setScoreGain(double linearGain);
  int setLoop({required bool enabled, int startTick = 0, int endTick = 0});

  int play();
  int pause();
  int stop();
  int seekToTick(int tick);
  int seekToSample(int samplePosition);

  SequencerTransportSnapshot readSnapshot();
  List<SequencerEmittedEvent> drainEmittedEvents({int maxEvents = 512});

  void dispose();
}
