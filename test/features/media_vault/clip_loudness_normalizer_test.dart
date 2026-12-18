import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/media_vault/domain/clip_loudness_normalizer.dart';

void main() {
  test('ClipLoudnessNormalizer computes -1 dBFS and -14 LUFS gains safely', () {
    final quiet = Float64List.fromList(List<double>.filled(256, 0.1));
    final peakMeta = ClipLoudnessNormalizer.analyze(
      quiet,
      target: NormalizationTarget.peakMinus1Dbfs,
    );
    expect(0.1 * peakMeta.gainLinear, closeTo(0.89125, 1e-4));

    final lufsMeta = ClipLoudnessNormalizer.analyze(
      quiet,
      target: NormalizationTarget.lufsMinus14,
    );
    expect(0.1 * lufsMeta.gainLinear, closeTo(0.199526, 1e-4));
  });
}
