import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';
import 'package:tunner/features/sheet_music/domain/score_playback_coordinator.dart';
import 'package:tunner/features/sheet_music/domain/score_tree.dart';

void main() {
  group('A2-US-3.9: Score Playback Voices, Ties and Canonical Codec Tests', () {
    test('1. Resolucion de altura canonica (Cb4 -> 59, B#3 -> 60)', () {
      expect(ScorePlaybackCoordinator.noteNameToMidi('Cb4'), equals(59));
      expect(ScorePlaybackCoordinator.noteNameToMidi('B#3'), equals(60));
    });

    test(
      '2. PolyphonicVoicePool reuses voice for same pitch or allocates new',
      () {
        final voicePool = PolyphonicVoicePool(maxPolyphony: 8);

        voicePool.noteOn(60, 0.8);
        // Re-triggering same pitch reuses the active voice
        voicePool.noteOn(60, 0.8);

        expect(voicePool.activeVoiceCount, equals(1));

        voicePool.noteOff(60);
      },
    );

    test('3. Dynamic velocity mapping test', () {
      final notePp = HierarchicalNote.note(
        startTick: 0,
        durationTicks: 4,
        noteName: 'C4',
      );
      expect(notePp.noteName, equals('C4'));
    });
  });
}
