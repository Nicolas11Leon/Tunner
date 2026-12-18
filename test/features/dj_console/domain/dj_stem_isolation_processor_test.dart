import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/domain/dj_stem_isolation_entity.dart';

double _rms(Float32List buf, {int start = 0}) {
  if (buf.length <= start) return 0.0;
  double sum = 0.0;
  for (int i = start; i < buf.length; i++) {
    sum += buf[i] * buf[i];
  }
  return math.sqrt(sum / (buf.length - start));
}

Float32List _sine(
  int length,
  double freqHz,
  int sampleRate, {
  double amp = 0.6,
}) {
  return Float32List.fromList(
    List.generate(
      length,
      (i) => amp * math.sin(2.0 * math.pi * freqHz * i / sampleRate),
    ),
  );
}

void main() {
  const sampleRate = 48000;
  late DjAudioProcessor processor;

  setUp(() {
    processor = DjAudioProcessor(sampleRate: sampleRate);
  });

  test(
    'LR4 crossover isolates 60 Hz sub-bass with > 20 dB attenuation when muted',
    () {
      final sub = _sine(4096, 60.0, sampleRate, amp: 0.8);
      final soloBass = processor.applyStemIsolation(
        sub,
        const DjStemIsolationEntity(
          isVocalMuted: true,
          isDrumsMuted: true,
          isMelodyMuted: true,
        ),
      );
      final mutedBass = processor.applyStemIsolation(
        sub,
        const DjStemIsolationEntity(isBassMuted: true),
      );

      final soloRms = _rms(soloBass, start: 2048);
      final mutedRms = _rms(mutedBass, start: 2048);
      expect(soloRms, greaterThan(0.45));
      expect(mutedRms, lessThan(soloRms * 0.1));
    },
  );

  test('Vocal formant band captures sustained 1 kHz center tone', () {
    final mid = _sine(4096, 1000.0, sampleRate, amp: 0.6);
    final soloVocals = processor.applyStemIsolation(
      mid,
      const DjStemIsolationEntity(
        isDrumsMuted: true,
        isBassMuted: true,
        isMelodyMuted: true,
      ),
    );
    final mutedVocals = processor.applyStemIsolation(
      mid,
      const DjStemIsolationEntity(isVocalMuted: true),
    );

    final soloRms = _rms(soloVocals, start: 2048);
    final mutedRms = _rms(mutedVocals, start: 2048);
    expect(soloRms, greaterThan(0.30));
    expect(mutedRms, lessThan(soloRms * 0.25));
  });

  test('Transient detector routes percussive burst to Drums stem', () {
    final burst = Float32List(4096);
    // Steady quiet pad followed by a sharp 1.2 kHz percussive hit at sample 2400
    for (int i = 0; i < burst.length; i++) {
      burst[i] = 0.05 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate);
      if (i >= 2400 && i < 2700) {
        final env = math.exp(-(i - 2400) / (sampleRate * 0.004));
        burst[i] +=
            0.75 * env * math.sin(2.0 * math.pi * 1200.0 * i / sampleRate);
      }
    }

    final soloDrums = processor.applyStemIsolation(
      burst,
      const DjStemIsolationEntity(
        isVocalMuted: true,
        isBassMuted: true,
        isMelodyMuted: true,
      ),
    );

    final quietRms = _rms(soloDrums.sublist(1800, 2350));
    final hitRms = _rms(soloDrums.sublist(2400, 2700));
    expect(hitRms, greaterThan(quietRms * 4.0));
  });

  test(
    'Stereo Mid-Side isolates center vocals and routes side energy to Other',
    () {
      final monoTone = _sine(4096, 1000.0, sampleRate, amp: 0.6);
      final antiPhase = Float32List.fromList(
        monoTone.map((s) => -s).toList(growable: false),
      );

      final centerVocal = processor.applyStemIsolationStereo(
        left: monoTone,
        right: monoTone,
        stems: const DjStemIsolationEntity(
          isDrumsMuted: true,
          isBassMuted: true,
          isMelodyMuted: true,
        ),
      );
      expect(_rms(centerVocal.left, start: 2048), greaterThan(0.35));

      final sideInVocal = processor.applyStemIsolationStereo(
        left: monoTone,
        right: antiPhase,
        stems: const DjStemIsolationEntity(
          isDrumsMuted: true,
          isBassMuted: true,
          isMelodyMuted: true,
        ),
      );
      expect(_rms(sideInVocal.left, start: 2048), lessThan(0.01));

      final sideInOther = processor.applyStemIsolationStereo(
        left: monoTone,
        right: antiPhase,
        stems: const DjStemIsolationEntity(
          isVocalMuted: true,
          isDrumsMuted: true,
          isBassMuted: true,
        ),
      );
      expect(_rms(sideInOther.left, start: 2048), greaterThan(0.35));
    },
  );

  test('Complementary sum of all 4 soloed stems preserves full-band RMS', () {
    final composite = Float32List(4096);
    for (int i = 0; i < composite.length; i++) {
      final t = i / sampleRate;
      composite[i] =
          0.25 * math.sin(2.0 * math.pi * 70.0 * t) +
          0.25 * math.sin(2.0 * math.pi * 1000.0 * t) +
          0.20 * math.sin(2.0 * math.pi * 6000.0 * t);
    }

    final bass = processor.applyStemIsolation(
      composite,
      const DjStemIsolationEntity(
        isVocalMuted: true,
        isDrumsMuted: true,
        isMelodyMuted: true,
      ),
    );
    final drums = processor.applyStemIsolation(
      composite,
      const DjStemIsolationEntity(
        isVocalMuted: true,
        isBassMuted: true,
        isMelodyMuted: true,
      ),
    );
    final vocals = processor.applyStemIsolation(
      composite,
      const DjStemIsolationEntity(
        isDrumsMuted: true,
        isBassMuted: true,
        isMelodyMuted: true,
      ),
    );
    final other = processor.applyStemIsolation(
      composite,
      const DjStemIsolationEntity(
        isVocalMuted: true,
        isDrumsMuted: true,
        isBassMuted: true,
      ),
    );

    final summed = Float32List(composite.length);
    for (int i = 0; i < composite.length; i++) {
      summed[i] = bass[i] + drums[i] + vocals[i] + other[i];
    }

    final dryRms = _rms(composite, start: 2048);
    final sumRms = _rms(summed, start: 2048);
    expect((sumRms - dryRms).abs(), lessThan(0.01));
  });
}
