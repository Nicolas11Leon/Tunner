import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/multimode_svf_filter.dart';

double _rms(List<double> x) {
  double sum = 0.0;
  for (final v in x) {
    sum += v * v;
  }
  return math.sqrt(sum / x.length);
}

void main() {
  group('MultimodeSvfFilter (MODULAR-03)', () {
    test(
      'attenuates high frequencies in lowPass and low frequencies in highPass',
      () {
        const fs = 48000.0;
        const n = 2048;
        final highTone = List<double>.generate(
          n,
          (i) => math.sin(2 * math.pi * 8000.0 * i / fs),
        );
        final lowTone = List<double>.generate(
          n,
          (i) => math.sin(2 * math.pi * 100.0 * i / fs),
        );

        final lp = MultimodeSvfFilter(
          mode: MultimodeFilterType.lowPass,
          cutoffHz: 500.0,
          resonance: 0.2,
          sampleRate: fs,
        );
        final lpHighOut = List<double>.from(highTone);
        lp.processBlock(lpHighOut);
        expect(_rms(lpHighOut.sublist(512)), lessThan(0.05));

        final hp = MultimodeSvfFilter(
          mode: MultimodeFilterType.highPass,
          cutoffHz: 1500.0,
          resonance: 0.2,
          sampleRate: fs,
        );
        final hpLowOut = List<double>.from(lowTone);
        hp.processBlock(hpLowOut);
        expect(_rms(hpLowOut.sublist(512)), lessThan(0.05));
      },
    );

    test(
      'self-oscillates stably at maximum resonance without NaN or blowup',
      () {
        final filter = MultimodeSvfFilter(
          mode: MultimodeFilterType.bandPass,
          cutoffHz: 1000.0,
          resonance: 1.0,
          sampleRate: 48000.0,
        );

        // Kick with a single unit impulse then feed silence
        filter.processSample(1.0);
        final tail = List<double>.generate(
          2048,
          (_) => filter.processSample(0.0),
        );

        expect(tail.every((v) => v.isFinite && v.abs() <= 4.5), isTrue);
        expect(_rms(tail.sublist(1024)), greaterThan(0.05));
      },
    );
  });
}
