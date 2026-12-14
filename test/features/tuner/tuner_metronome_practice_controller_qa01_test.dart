import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _Metronome implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  int starts = 0;
  int stops = 0;
  int lastBpm = 0;
  int lastTicks = 0;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {
    starts++;
    lastBpm = bpm;
    lastTicks = ticksPerMeasure;
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

void main() {
  testWidgets('guided warmup advances the circle of fifths by timed step', (
    tester,
  ) async {
    final vm = TunerViewModel(metronomeService: _Metronome());
    addTearDown(vm.dispose);

    vm.startGuidedWarmupRoutine();
    expect(vm.isWarmupActive, isTrue);
    expect(vm.warmupStepIndex, 0);
    await tester.pump(const Duration(seconds: 26));
    expect(vm.warmupRemainingSeconds, 274);
    expect(vm.warmupStepIndex, 1);

    vm.stopGuidedWarmupRoutine();
    expect(vm.isWarmupActive, isFalse);
    expect(vm.warmupRemainingSeconds, 0);
  });

  test(
    'covers tuner tempo, measure, count-in, and routine transitions',
    () async {
      final metronome = _Metronome();
      final vm = TunerViewModel(metronomeService: metronome);
      addTearDown(vm.dispose);
      vm.createWorkspaceScore(
        title: 'QA transport',
        bpm: 120,
        timeSignature: TimeSignature.commonTime44,
        initialMeasures: 4,
      );

      vm.updateBpm(5);
      expect(vm.bpm, 20);
      vm.updateBpm(500);
      expect(vm.bpm, 300);
      vm.decrementBpm(280);
      expect(vm.bpm, 20);
      vm.incrementBpm(25);
      expect(vm.bpm, 45);

      vm.selectMeasure(2);
      expect(vm.currentMeasureIndex, 2);
      vm.selectMeasure(-1);
      expect(vm.currentMeasureIndex, 2);
      vm.nextMeasure();
      expect(vm.currentMeasureIndex, 3);
      vm.nextMeasure();
      expect(vm.currentMeasureIndex, 0);
      vm.previousMeasure();
      expect(vm.currentMeasureIndex, 3);

      vm.setCustomTimeSignature(const TimeSignature(3, 4));
      expect(vm.currentMeasureTimeSignature, const TimeSignature(3, 4));
      vm.setCustomTimeSignature(null);
      expect(vm.currentMeasureTimeSignature, TimeSignature.commonTime44);

      vm.recordTapTempo(1000);
      expect(vm.lastTapTempoResult?.isCalibrated, isFalse);
      vm.recordTapTempo(1500);
      expect(vm.lastTapTempoResult?.isCalibrated, isTrue);
      expect(vm.bpm, 120);
      vm.resetTapTempo();
      expect(vm.lastTapTempoResult, isNull);

      vm.toggleScorePlayback();
      expect(vm.isScorePlaybackEnabled, isFalse);
      vm.toggleScorePlayback();
      expect(vm.isScorePlaybackEnabled, isTrue);

      vm.armAutoRecord();
      expect(vm.isAutoRecordArmed, isTrue);
      vm.disarmAutoRecord();
      expect(vm.isAutoRecordArmed, isFalse);

      await vm.startSongWithCountIn();
      expect(vm.isMetronomePlaying, isTrue);
      expect(vm.isCountingIn, isTrue);
      expect(metronome.starts, 1);
      expect(metronome.lastBpm, 120);
      expect(metronome.lastTicks, 16);
      for (final tick in [0, 4, 8, 12]) {
        metronome.onSubTick?.call(tick);
      }
      expect(vm.isCountingIn, isFalse);
      expect(vm.currentSubTick, -1);

      final bpmBeforeReconfigure = vm.bpm;
      vm.incrementBpm(5);
      await Future<void>.delayed(Duration.zero);
      expect(vm.bpm, bpmBeforeReconfigure + 5);
      expect(metronome.stops, 1);
      expect(metronome.lastBpm, vm.bpm);
      expect(metronome.starts, 2);

      vm.setCustomTimeSignature(const TimeSignature(3, 4));
      await Future<void>.delayed(Duration.zero);
      expect(vm.currentMeasureTimeSignature, const TimeSignature(3, 4));
      expect(metronome.lastTicks, 12);
      expect(metronome.starts, 3);
      vm.setCustomTimeSignature(null);
      await Future<void>.delayed(Duration.zero);
      expect(vm.currentMeasureTimeSignature, TimeSignature.commonTime44);
      expect(metronome.lastTicks, 16);
      expect(metronome.starts, 4);

      vm.startProgressiveBpmRamp(stepBpm: 3, measuresInterval: 1);
      expect(vm.isBpmRampActive, isTrue);
      vm.stopProgressiveBpmRamp();
      expect(vm.isBpmRampActive, isFalse);
      vm.startGuidedWarmupRoutine();
      expect(vm.isWarmupActive, isTrue);
      expect(vm.warmupRemainingSeconds, 300);
      vm.stopGuidedWarmupRoutine();
      expect(vm.isWarmupActive, isFalse);
      expect(vm.warmupRemainingSeconds, 0);
      vm.stopSong();
      await Future<void>.delayed(Duration.zero);
      expect(vm.isMetronomePlaying, isFalse);
      expect(metronome.stops, greaterThan(0));
    },
  );
}
