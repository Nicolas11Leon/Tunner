import 'dart:async';

import '../../audio_synthesizer/domain/i_sample_accurate_sequencer.dart';
import '../domain/i_metronome_service.dart';

/// Reloj de práctica basado en las muestras del secuenciador de audio.
/// El controlador de práctica conserva la emisión de sus propios sonidos.
class NativeMetronomeService
    implements IMeteredMetronomeService, IMetronomeVisualClock {
  final ISampleAccurateSequencer sequencer;
  final IMeteredMetronomeService fallback;
  final Stopwatch _elapsed = Stopwatch();
  Timer? _poll;
  SequencerTransportSnapshot? _previous;
  SequencerTransportSnapshot? _anchor;
  int _anchorMicros = 0;
  int _lastOrdinal = -1;
  int _ticksPerMeasure = 16;
  bool _usingFallback = false;
  bool _active = false;

  // PPQ 960 / 4 semicorcheas por negra.
  static const double _ppqPerSubTick = 240;
  // Muestreo inferior al presupuesto visual de 10 ms, con margen para el UI.
  static const Duration _pollInterval = Duration(milliseconds: 4);

  NativeMetronomeService(this.sequencer, this.fallback);

  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  double? get currentSubTickPosition {
    final snap = _anchor;
    if (!_active ||
        _usingFallback ||
        snap == null ||
        snap.state != SequencerTransportState.playing) {
      return null;
    }
    final elapsed = (_elapsed.elapsedMicroseconds - _anchorMicros).clamp(
      0,
      10000,
    );
    final ticks = snap.currentTick + elapsed * snap.currentBpm * 960 / 60000000;
    return (ticks / _ppqPerSubTick) % _ticksPerMeasure;
  }

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) =>
      startWithMeter(bpm, ticksPerMeasure: ticksPerMeasure);

  @override
  Future<void> startWithMeter(
    int bpm, {
    int ticksPerMeasure = 16,
    int meterDenominator = 4,
  }) async {
    await stop();
    _ticksPerMeasure = ticksPerMeasure.clamp(1, 64);
    final denominator = meterDenominator.clamp(1, 16);
    final quarterBpm = bpm.clamp(20, 300) * 4 / denominator;
    final numerator = _ticksPerMeasure * denominator ~/ 16;
    final prior = sequencer.readSnapshot();
    if (!sequencer.isAvailable ||
        prior.state != SequencerTransportState.stopped ||
        quarterBpm < 20 ||
        quarterBpm > 300 ||
        numerator < 1 ||
        _ticksPerMeasure * denominator % 16 != 0) {
      await _startFallback(bpm, ticksPerMeasure, meterDenominator);
      return;
    }
    _previous = prior;
    final results = [
      sequencer.setLoop(enabled: false),
      sequencer.setScoreEnabled(false),
      sequencer.setMetronomeEnabled(false),
      sequencer.setMeter(numerator, denominator),
      sequencer.setBpm(quarterBpm),
      sequencer.seekToTick(0),
      sequencer.play(),
    ];
    if (results.any((result) => result != 0)) {
      _restore();
      await _startFallback(bpm, ticksPerMeasure, meterDenominator);
      return;
    }
    _active = true;
    _lastOrdinal = 0;
    _elapsed
      ..reset()
      ..start();
    onSubTick?.call(0);
    _poll = Timer.periodic(_pollInterval, (_) => _sample());
  }

  Future<void> _startFallback(int bpm, int ticks, int denominator) async {
    _usingFallback = true;
    fallback.onSubTick = (tick) => onSubTick?.call(tick);
    await fallback.startWithMeter(
      bpm,
      ticksPerMeasure: ticks,
      meterDenominator: denominator,
    );
  }

  void _sample() {
    final snap = sequencer.readSnapshot();
    if (snap.state != SequencerTransportState.playing) return;
    if (_anchor == null || snap.samplePosition != _anchor!.samplePosition) {
      _anchor = snap;
      _anchorMicros = _elapsed.elapsedMicroseconds;
    }
    final ordinal = (snap.currentTick / _ppqPerSubTick).floor();
    // Evita reproducir una ráfaga de sonidos tras una suspensión larga.
    if (ordinal - _lastOrdinal > _ticksPerMeasure) {
      _lastOrdinal = ordinal - _ticksPerMeasure;
    }
    while (_active && _lastOrdinal < ordinal) {
      _lastOrdinal++;
      onSubTick?.call(_lastOrdinal % _ticksPerMeasure);
    }
  }

  void _restore() {
    final prior = _previous;
    if (prior == null) return;
    sequencer.stop();
    sequencer.setScoreEnabled(prior.scoreEnabled);
    sequencer.setMetronomeEnabled(prior.metronomeEnabled);
    sequencer.setMeter(prior.meterNumerator, prior.meterDenominator);
    sequencer.setBpm(prior.currentBpm);
    sequencer.setLoop(
      enabled: prior.loopEnabled,
      startTick: prior.loopStartTick,
      endTick: prior.loopEndTick,
    );
    sequencer.seekToTick(prior.currentTick.round());
    _previous = null;
  }

  @override
  Future<void> stop() async {
    _active = false;
    _poll?.cancel();
    _poll = null;
    _elapsed.stop();
    _anchor = null;
    _lastOrdinal = -1;
    if (_usingFallback) {
      _usingFallback = false;
      await fallback.stop();
    }
    _restore();
  }
}
