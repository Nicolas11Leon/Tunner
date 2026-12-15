import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/i_sample_accurate_sequencer.dart';
import 'package:tunner/features/metronome/data/native_metronome_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';

class _Transport implements ISampleAccurateSequencer {
  @override
  bool isAvailable = true;
  double tick = 0;
  double bpm = 120;
  bool playing = false;
  final calls = <String>[];

  @override
  SequencerTransportSnapshot readSnapshot() => SequencerTransportSnapshot(
    sequence: 0,
    samplePosition: tick.round(),
    totalScoreTicks: 0,
    currentTick: tick,
    currentBpm: bpm,
    beatPhase: 0,
    state: playing
        ? SequencerTransportState.playing
        : SequencerTransportState.stopped,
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

  @override
  int setBpm(double value) {
    bpm = value;
    return 0;
  }

  @override
  int setMeter(int n, int d) {
    calls.add('meter:$n/$d');
    return 0;
  }

  @override
  int setLoop({required bool enabled, int startTick = 0, int endTick = 0}) => 0;
  @override
  int setScoreEnabled(bool enabled) {
    calls.add('score:$enabled');
    return 0;
  }

  @override
  int setMetronomeEnabled(bool enabled) => 0;
  @override
  int seekToTick(int value) {
    tick = value.toDouble();
    return 0;
  }

  @override
  int play() {
    playing = true;
    return 0;
  }

  @override
  int stop() {
    playing = false;
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fallback implements IMeteredMetronomeService {
  bool started = false;
  @override
  void Function(int)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {
    started = true;
  }

  @override
  Future<void> startWithMeter(
    int bpm, {
    int ticksPerMeasure = 16,
    int meterDenominator = 4,
  }) async {
    started = true;
  }

  @override
  Future<void> stop() async {
    started = false;
  }
}

void main() {
  testWidgets(
    'proyecta el transporte y emite semicorcheas al cruzar compases',
    (tester) async {
      final transport = _Transport();
      final fallback = _Fallback();
      final clock = NativeMetronomeService(transport, fallback);
      final ticks = <int>[];
      clock.onSubTick = ticks.add;
      await clock.startWithMeter(120, ticksPerMeasure: 12, meterDenominator: 8);
      expect(transport.bpm, 60);
      expect(transport.calls, contains('meter:6/8'));
      expect(ticks, [0]);
      transport.tick = 240.0;
      await tester.pump(const Duration(milliseconds: 5));
      transport.tick = 13 * 240.0;
      await tester.pump(const Duration(milliseconds: 5));
      expect(ticks.last, 1);
      expect(ticks, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 0, 1]);
      expect(clock.currentSubTickPosition, inInclusiveRange(1, 2));
      await clock.stop();
      expect(clock.currentSubTickPosition, isNull);
      expect(transport.playing, isFalse);
      expect(transport.calls, contains('score:true'));
    },
  );

  test('usa el reloj local si el transporte está ocupado', () async {
    final transport = _Transport()..playing = true;
    final fallback = _Fallback();
    final clock = NativeMetronomeService(transport, fallback);
    await clock.start(120);
    expect(fallback.started, isTrue);
    expect(transport.playing, isTrue);
    expect(clock.currentSubTickPosition, isNull);
    await clock.stop();
    expect(fallback.started, isFalse);
    expect(transport.playing, isTrue);
  });
}
