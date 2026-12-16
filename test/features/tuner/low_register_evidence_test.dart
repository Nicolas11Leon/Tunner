import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner/domain/tuner_dsp_constants.dart';

void main() {
  test('B0 requires 2.25 periods at the effective sample rate', () {
    expect(TunerDspConstants.minimumEvidenceSamples(48000, 30.87), 3499);
    expect(TunerDspConstants.minimumEvidenceSamples(96000, 30.87), 6998);
    expect(TunerDspConstants.minimumEvidenceSamples(48000, 82.41), 0);
    expect(TunerDspConstants.minimumEvidenceSamples(48000, double.nan), 0);
  });

  for (final rate in [44100, 48000, 96000]) {
    test('B0 settles without octave errors at $rate Hz', () {
      final pipeline = PitchAnalysisPipeline(sampleRate: rate);
      const frequency = 30.87;
      double? last;
      for (var block = 0; block < 24; block++) {
        final pcm = Uint8List(1024);
        final view = ByteData.sublistView(pcm);
        for (var i = 0; i < 512; i++) {
          final phase = 2 * math.pi * frequency * (block * 512 + i) / rate;
          final signal = 0.45 * math.sin(phase) + 0.12 * math.sin(2 * phase);
          view.setInt16(i * 2, (signal * 32767).round(), Endian.little);
        }
        final result = pipeline.processPcm16(pcm)?.confirmedPitchHz;
        if (result != null) last = result;
      }
      expect(last, isNotNull);
      final cents = 1200 * math.log(last! / frequency) / math.ln2;
      expect(cents.abs(), lessThan(2));
    });
  }
}
