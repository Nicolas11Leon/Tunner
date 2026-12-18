import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/sheet_music/domain/score_dynamics_engine.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';

class _RecordingVoicePool extends PolyphonicVoicePool {
  final List<(int midi, double velocity)> noteOnEvents = [];

  @override
  void noteOn(int midiNote, double velocity, {double? frequency}) {
    noteOnEvents.add((midiNote, velocity));
    super.noteOn(midiNote, velocity, frequency: frequency);
  }
}

void main() {
  group('ScoreDynamicsTimeline (NOTATION-03)', () {
    test('maps pp..ff markings and interpolates crescendo/diminuendo', () {
      const timeline = ScoreDynamicsTimeline(
        markings: [
          ScoreDynamicMarking(
            measureIndex: 0,
            subTick: 0,
            level: ScoreDynamicLevel.pp,
          ),
        ],
        hairpins: [
          ScoreDynamicHairpin(
            startMeasure: 0,
            startSubTick: 4,
            endMeasure: 0,
            endSubTick: 12,
            startLevel: ScoreDynamicLevel.p,
            endLevel: ScoreDynamicLevel.ff,
          ),
          ScoreDynamicHairpin(
            startMeasure: 1,
            startSubTick: 0,
            endMeasure: 1,
            endSubTick: 8,
            startLevel: ScoreDynamicLevel.ff,
            endLevel: ScoreDynamicLevel.pp,
          ),
        ],
      );

      expect(
        timeline.velocityAt(measureIndex: 0, subTick: 0, ticksPerMeasure: 16),
        closeTo(ScoreDynamicLevel.pp.normalizedGain, 1e-6),
      );
      expect(
        timeline.midiVelocityAt(
          measureIndex: 0,
          subTick: 0,
          ticksPerMeasure: 16,
        ),
        ScoreDynamicLevel.pp.midiVelocity,
      );

      // Midpoint of crescendo p (0.42) -> ff (0.95) = 0.685
      expect(
        timeline.velocityAt(measureIndex: 0, subTick: 8, ticksPerMeasure: 16),
        closeTo((0.42 + 0.95) * 0.5, 1e-6),
      );

      // Held at ff after crescendo completes before diminuendo starts
      expect(
        timeline.velocityAt(measureIndex: 0, subTick: 14, ticksPerMeasure: 16),
        closeTo(ScoreDynamicLevel.ff.normalizedGain, 1e-6),
      );

      // Diminuendo midpoint ff (0.95) -> pp (0.28) = 0.615
      expect(
        timeline.velocityAt(measureIndex: 1, subTick: 4, ticksPerMeasure: 16),
        closeTo((0.95 + 0.28) * 0.5, 1e-6),
      );
    });

    test(
      'ScorePlaybackCoordinator dispatches dynamic velocities to voicePool',
      () {
        final pool = _RecordingVoicePool();
        final coordinator = ScorePlaybackCoordinator(voicePool: pool);
        coordinator.setDynamicsTimeline(
          const ScoreDynamicsTimeline(
            markings: [
              ScoreDynamicMarking(
                measureIndex: 0,
                subTick: 0,
                level: ScoreDynamicLevel.pp,
              ),
              ScoreDynamicMarking(
                measureIndex: 0,
                subTick: 4,
                level: ScoreDynamicLevel.ff,
              ),
            ],
          ),
        );

        final score = HierarchicalScore(
          title: 'Dynamics Test',
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: const [
                HierarchicalNote(
                  noteName: 'C4',
                  startTick: 0,
                  durationTicks: 4,
                ),
                HierarchicalNote(
                  noteName: 'E4',
                  startTick: 4,
                  durationTicks: 4,
                ),
              ],
            ),
          ],
        );

        coordinator.startPlayback(score: score);
        for (int i = 0; i < 4; i++) {
          coordinator.advanceTick();
        }
        coordinator.stopPlayback();

        expect(pool.noteOnEvents.length, 2);
        expect(
          pool.noteOnEvents[0].$2,
          closeTo(ScoreDynamicLevel.pp.normalizedGain, 1e-6),
        );
        expect(
          pool.noteOnEvents[1].$2,
          closeTo(ScoreDynamicLevel.ff.normalizedGain, 1e-6),
        );
        coordinator.dispose();
      },
    );
  });
}
