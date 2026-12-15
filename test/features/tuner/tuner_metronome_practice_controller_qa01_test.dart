import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/core/music_domain/song_package_entity.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/tuner_viewmodel.dart';

class _Pitch extends NoOpPitchDetectorService {
  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}
}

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

  test('evaluates sounded notes and completes a practice report', () async {
    final pitch = _Pitch();
    final metronome = _Metronome();
    final vm = TunerViewModel(pitchService: pitch, metronomeService: metronome);
    addTearDown(vm.dispose);
    const meter = TimeSignature.commonTime44;
    final score = HierarchicalScore(
      title: 'Practice evaluation',
      baseBpm: 120,
      measures: [
        MeasureEntity(
          index: 0,
          timeSignature: meter,
          notes: [
            HierarchicalNote.note(
              startTick: 0,
              durationTicks: 4,
              noteName: 'A4',
            ),
            HierarchicalNote.note(
              startTick: 4,
              durationTicks: 4,
              noteName: 'C4',
            ),
          ],
        ),
      ],
    );
    vm.loadSongPackage(
      SongPackage(
        id: 'practice-evaluation',
        title: 'Practice evaluation',
        composer: 'QA',
        genre: MusicGenre.classical,
        difficulty: SongDifficulty.beginner,
        defaultBpm: 120,
        score: score,
        tracks: const [],
      ),
    );
    vm.togglePracticeMode();
    await vm.startSongWithCountIn();
    for (final tick in [0, 4, 8, 12]) {
      metronome.onSubTick?.call(tick);
    }

    await Future<void>.delayed(const Duration(milliseconds: 80));
    pitch.onPitchDetected?.call(440);
    metronome.onSubTick?.call(0);
    expect(vm.expectedNote?.noteName, 'A4');
    expect(vm.isNoteCorrect, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 80));
    pitch.onPitchDetected?.call(261.63);
    metronome.onSubTick?.call(4);
    expect(vm.practiceEvaluationsCount, 1);
    expect(vm.expectedNote?.noteName, 'C4');
    expect(vm.isNoteCorrect, isTrue);

    metronome.onSubTick?.call(8);
    expect(vm.practiceEvaluationsCount, 2);
    await vm.completeManualPracticeSession();
    expect(vm.lastReport, isNotNull);
    expect(vm.lastReport!.songTitle, 'Practice evaluation');
    expect(vm.sessionHistory, hasLength(1));
  });

  test(
    'Smart Wait evaluates the first tick after count-in before holding',
    () async {
      final pitch = _Pitch();
      final metronome = _Metronome();
      final vm = TunerViewModel(
        pitchService: pitch,
        metronomeService: metronome,
      );
      addTearDown(vm.dispose);
      const meter = TimeSignature.commonTime44;
      vm.loadSongPackage(
        SongPackage(
          id: 'smart-wait-start',
          title: 'Smart Wait start',
          composer: 'QA',
          genre: MusicGenre.classical,
          difficulty: SongDifficulty.beginner,
          defaultBpm: 120,
          score: HierarchicalScore(
            title: 'Smart Wait start',
            baseBpm: 120,
            measures: [
              MeasureEntity(
                index: 0,
                timeSignature: meter,
                notes: [
                  HierarchicalNote.note(
                    startTick: 0,
                    durationTicks: meter.totalTicks,
                    noteName: 'A4',
                  ),
                ],
              ),
            ],
          ),
          tracks: const [],
        ),
      );
      await vm.loadPersistedState();
      vm.togglePracticeMode();
      vm.toggleSmartWait();
      expect(vm.isPracticeMode, isTrue);
      expect(vm.isSmartWaitEnabled, isTrue);
      await vm.startSongWithCountIn();
      for (final tick in [0, 4, 8, 12]) {
        metronome.onSubTick?.call(tick);
      }

      expect(vm.isSmartWaitEnabled, isTrue);
      expect(vm.isCountingIn, isFalse);
      expect(vm.currentSubTick, -1);
      expect(vm.isNoteCorrect, isFalse);
      expect(vm.expectedNote?.noteName, 'A4');
      expect(vm.expectedNote?.isRest, isFalse);
      metronome.onSubTick?.call(0);
      expect(vm.currentSubTick, 0);
      expect(vm.expectedNote?.noteName, 'A4');
      expect(vm.isNoteCorrect, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      pitch.onPitchDetected?.call(440);
      expect(vm.isNoteCorrect, isTrue);
      metronome.onSubTick?.call(4);
      expect(vm.currentSubTick, 4);
    },
  );
}
