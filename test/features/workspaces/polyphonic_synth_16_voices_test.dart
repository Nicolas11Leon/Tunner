import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/polyphonic/polyphonic_voice_pool.dart';

void main() {
  group('PolyphonicSynth 16-Voice Pool (MODULAR-18)', () {
    test('allocates up to 16 simultaneous voices cleanly', () {
      final pool = PolyphonicVoicePool(maxPolyphony: 16);
      for (int i = 0; i < 16; i++) {
        pool.noteOn(48 + i, 0.8);
      }
      expect(pool.activeVoiceCount, 16);
      expect(pool.maxPolyphony, 16);

      // 17th voice steals cleanly without exceeding 16
      pool.noteOn(72, 0.8);
      expect(pool.activeVoiceCount, 16);
      pool.panic();
      expect(pool.activeVoiceCount, 0);
    });
  });
}
