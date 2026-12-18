import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/music_domain/score_tree.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/sheet_music/domain/score_articulation_engine.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';

class _ArticulationVoicePool extends PolyphonicVoicePool {
  final List<(String type, int midi, double vel)> events = [];

  @override
  void noteOn(int midiNote, double velocity, {double? frequency}) {
    events.add(('on', midiNote, velocity));
    super.noteOn(midiNote, velocity, frequency: frequency);
  }

  @override
  void noteOff(int midiNote) {
    events.add(('off', midiNote, 0.0));
    super.noteOff(midiNote);
  }
}

void main() {
  group('ScoreArticulationEngine (NOTATION-04)', () {
    test('computes gate ratios and fermata/trill plans', () {
      const staccato = HierarchicalNote(
        startTick: 0,
        durationTicks: 4,
        noteName: 'C4',
        articulation: 'staccato',
      );
      const legato = HierarchicalNote(
        startTick: 0,
        durationTicks: 4,
        noteName: 'C4',
        articulation: 'legato',
      );
      const fermata = HierarchicalNote(
        startTick: 0,
        durationTicks: 4,
        noteName: 'C4',
        articulation: 'fermata',
      );

      expect(
        ScoreArticulationEngine.planForNote(staccato).effectiveDurationTicks(4),
        2,
      );
      expect(
        ScoreArticulationEngine.planForNote(legato).effectiveDurationTicks(4),
        4,
      );
      expect(
        ScoreArticulationEngine.planForNote(fermata).effectiveDurationTicks(4),
        8,
      );
    });

    test(
      'ScorePlaybackCoordinator applies staccato early noteOff and trill oscillation',
      () {
        final pool = _ArticulationVoicePool();
        final coordinator = ScorePlaybackCoordinator(voicePool: pool);

        final score = HierarchicalScore(
          title: 'Articulation Test',
          measures: [
            MeasureEntity(
              index: 0,
              timeSignature: TimeSignature.commonTime44,
              notes: const [
                HierarchicalNote(
                  startTick: 0,
                  durationTicks: 4,
                  noteName: 'C4',
                  articulation: 'staccato',
                ),
                HierarchicalNote(
                  startTick: 4,
                  durationTicks: 4,
                  noteName: 'E4',
                  articulation: 'trill',
                ),
              ],
            ),
          ],
        );

        coordinator.startPlayback(score: score);
        // Tick 0: C4 noteOn
        // Tick 1: nothing
        // Tick 2: C4 staccato noteOff (50% of 4 = 2)
        coordinator.advanceTick();
        coordinator.advanceTick();
        expect(pool.events.any((e) => e.$1 == 'off' && e.$2 == 60), isTrue);

        // Tick 4: E4 (64) trill noteOn; Tick 5: oscillates to F#4 (66)
        coordinator.advanceTick();
        coordinator.advanceTick();
        coordinator.advanceTick();
        expect(pool.events.any((e) => e.$1 == 'on' && e.$2 == 64), isTrue);
        expect(pool.events.any((e) => e.$1 == 'on' && e.$2 == 66), isTrue);

        coordinator.stopPlayback();
        coordinator.dispose();
      },
    );
  });
}
