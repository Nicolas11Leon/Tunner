import 'dart:math' as math;
import 'dart:typed_data';
import 'audio_dsp_constants.dart';

/// Estrategia de interpolacion para conversion de frecuencia de muestreo.
enum ResampleQuality {
  /// Interpolacion lineal O(N) de baja complejidad computacional.
  linear,

  /// Interpolacion sinc enventanada por Hann (16 taps) con filtro anti-aliasing
  /// proporcional en submuestreo.
  windowedSinc,
}

/// Remuestreador de audio en Pure Dart con soporte para interpolacion sinc
/// enventanada (band-limited) e interpolacion lineal.
class AudioResampler {
  /// Semiancho del kernel sinc enventanado en muestras (K = 8 -> 2*K = 16 taps).
  /// Ofrece una transicion estrecha y atenuacion de lobulos laterales > 44 dB
  /// bajo ventana de Hann con costo acotado en Isolates offline.
  static const int sincHalfWidth = ResamplerDspConstants.sincHalfWidth;

  const AudioResampler._();

  /// Remuestrea un arreglo monoaural [input] desde [sourceRate] hacia [targetRate].
  static Float64List resample(
    List<double> input, {
    required int sourceRate,
    required int targetRate,
    ResampleQuality quality = ResampleQuality.windowedSinc,
  }) {
    if (input.isEmpty || sourceRate <= 0 || targetRate <= 0) {
      return Float64List(0);
    }
    if (sourceRate == targetRate) {
      return input is Float64List ? input : Float64List.fromList(input);
    }

    final double ratio = sourceRate / targetRate;
    final int outLen = math.max(1, (input.length / ratio).round());
    final output = Float64List(outLen);

    if (quality == ResampleQuality.linear || input.length < 4) {
      for (int i = 0; i < outLen; i++) {
        final double srcPos = i * ratio;
        final int idx0 = srcPos.floor();
        if (idx0 >= input.length) break;
        final int idx1 = math.min(idx0 + 1, input.length - 1);
        final double frac = srcPos - idx0;
        final double s0 = input[idx0].isFinite ? input[idx0] : 0.0;
        final double s1 = input[idx1].isFinite ? input[idx1] : 0.0;
        output[i] = s0 + (s1 - s0) * frac;
      }
      return output;
    }

    // Factor de corte anti-aliasing: fc = min(1.0, targetRate / sourceRate).
    // Cuando targetRate < sourceRate, ensancha la funcion sinc para suprimir
    // componentes sobre la nueva frecuencia de Nyquist (targetRate / 2).
    final double cutoff = math.min(1.0, targetRate / sourceRate);
    final int halfWidth = cutoff < 1.0
        ? math.min(24, (sincHalfWidth / cutoff).ceil())
        : sincHalfWidth;
    final double invHalfWidth = 1.0 / halfWidth;

    for (int i = 0; i < outLen; i++) {
      final double srcPos = i * ratio;
      final int center = srcPos.floor();
      final int startIdx = center - halfWidth + 1;
      final int endIdx = center + halfWidth;

      double acc = 0.0;
      double weightSum = 0.0;

      for (int n = startIdx; n <= endIdx; n++) {
        if (n < 0 || n >= input.length) continue;
        final double delta = srcPos - n;
        final double normPos = delta * invHalfWidth;
        if (normPos.abs() >= 1.0) continue;

        final double window = 0.5 * (1.0 + math.cos(math.pi * normPos));
        final double z = cutoff * delta;
        final double sincVal;
        if (z.abs() < ResamplerDspConstants.sincZeroTolerance) {
          sincVal = 1.0;
        } else {
          final double piZ = math.pi * z;
          sincVal = math.sin(piZ) / piZ;
        }
        final double w = sincVal * window;
        final double sample = input[n].isFinite ? input[n] : 0.0;
        acc += sample * w;
        weightSum += w;
      }

      output[i] = weightSum.abs() > ResamplerDspConstants.minimumWeightSum
          ? (acc / weightSum)
          : 0.0;
    }

    return output;
  }

  /// Remuestrea canales estereo planares ([left], [right]) desde [sourceRate]
  /// hacia [targetRate].
  static ({Float64List left, Float64List right}) resampleStereo({
    required List<double> left,
    required List<double> right,
    required int sourceRate,
    required int targetRate,
    ResampleQuality quality = ResampleQuality.windowedSinc,
  }) {
    return (
      left: resample(
        left,
        sourceRate: sourceRate,
        targetRate: targetRate,
        quality: quality,
      ),
      right: resample(
        right,
        sourceRate: sourceRate,
        targetRate: targetRate,
        quality: quality,
      ),
    );
  }
}
