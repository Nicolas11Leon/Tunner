import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/clip_silence_auto_trimmer.dart';

void main() {
  test(
    'ClipSilenceAutoTrimmer strips leading and trailing silence with padding',
    () {
      final samples = Float64List(1000);
      for (var i = 200; i < 600; i++) {
        samples[i] = 0.25;
      }

      final range = ClipSilenceAutoTrimmer.detectTrimRange(
        samples,
        thresholdDb: -40.0,
        padSamples: 20,
      );
      expect(range.startSample, 180);
      expect(range.endSample, 620);
      expect(range.trimmedLength, 440);
    },
  );
}
