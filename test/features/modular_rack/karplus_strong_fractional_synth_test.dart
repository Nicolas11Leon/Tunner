import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/modular_rack/domain/karplus_strong_fractional_synth.dart';

void main() {
  test('KarplusStrongFractionalSynth renders accurate high-register pitch', () {
    const sampleRate = 48000.0;
    const targetHz = 1318.51; // E6 high guitar/harp register
    final synth = KarplusStrongFractionalSynth(sampleRate: sampleRate);
    final samples = synth.renderPluck(frequencyHz: targetHz, numSamples: 8192);

    expect(samples.length, 8192);
    expect(samples.every((s) => s.isFinite && s.abs() <= 2.0), isTrue);

    // Autocorrelation peak after transient settling should align with T = fs / f0.
    const start = 2048;
    const len = 2048;
    double autocorr(int lag) {
      var sum = 0.0;
      for (var i = start; i < start + len; i++) {
        sum += samples[i] * samples[i + lag];
      }
      return sum;
    }

    final expectedLag = (sampleRate / targetHz).round();
    var bestLag = 20;
    var bestVal = -double.infinity;
    for (var lag = 20; lag <= 60; lag++) {
      final val = autocorr(lag);
      if (val > bestVal) {
        bestVal = val;
        bestLag = lag;
      }
    }
    expect((bestLag - expectedLag).abs(), lessThanOrEqualTo(1));
    expect(math.sqrt(bestVal / len), greaterThan(0.0));
  });
}
