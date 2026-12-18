import 'dart:math' as math;
import 'dart:typed_data';

enum NormalizationTarget { peakMinus1Dbfs, lufsMinus14 }

class ClipNormalizationMetadata {
  const ClipNormalizationMetadata({
    required this.gainLinear,
    required this.gainDb,
    required this.measuredPeakDbfs,
    required this.measuredRmsDbfs,
  });

  final double gainLinear;
  final double gainDb;
  final double measuredPeakDbfs;
  final double measuredRmsDbfs;
}

/// Non-destructive clip normalizer computing gain metadata without mutating
/// the underlying source audio file.
class ClipLoudnessNormalizer {
  const ClipLoudnessNormalizer._();

  static const double _minus1DbfsLinear = 0.8912509381337456; // 10^(-1/20)
  static const double _minus14LufsRmsLinear =
      0.19952623149688797; // 10^(-14/20)

  static ClipNormalizationMetadata analyze(
    Float64List samples, {
    NormalizationTarget target = NormalizationTarget.peakMinus1Dbfs,
  }) {
    if (samples.isEmpty) {
      return const ClipNormalizationMetadata(
        gainLinear: 1.0,
        gainDb: 0.0,
        measuredPeakDbfs: -120.0,
        measuredRmsDbfs: -120.0,
      );
    }

    var peak = 0.0;
    var sumSq = 0.0;
    for (final s in samples) {
      final a = s.abs();
      if (a > peak) peak = a;
      sumSq += s * s;
    }
    final rms = math.sqrt(sumSq / samples.length);
    final peakDb = peak > 1e-6 ? 20.0 * math.log(peak) / math.ln10 : -120.0;
    final rmsDb = rms > 1e-6 ? 20.0 * math.log(rms) / math.ln10 : -120.0;

    double gain = 1.0;
    if (target == NormalizationTarget.peakMinus1Dbfs && peak > 1e-6) {
      gain = _minus1DbfsLinear / peak;
    } else if (target == NormalizationTarget.lufsMinus14 && rms > 1e-6) {
      gain = _minus14LufsRmsLinear / rms;
      if (peak * gain > _minus1DbfsLinear) {
        gain = _minus1DbfsLinear / peak;
      }
    }
    final gainDb = 20.0 * math.log(gain) / math.ln10;

    return ClipNormalizationMetadata(
      gainLinear: gain,
      gainDb: gainDb,
      measuredPeakDbfs: peakDb,
      measuredRmsDbfs: rmsDb,
    );
  }
}
