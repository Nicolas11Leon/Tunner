import 'dart:math' as math;
import 'dart:typed_data';
import 'i_native_dsp_bridge.dart';

/// Implementación de respaldo (fallback) en Dart puro para el motor DSP.
/// Garantiza ejecución determinista y completa en cualquier plataforma sin requerir
/// la precompilación o enlace dinámico de bibliotecas binarias C/Rust.
class NativeDspBridgeFallback implements INativeDspBridge {
  const NativeDspBridgeFallback();

  @override
  bool get isNativeAvailable => false;

  @override
  String get engineName => 'Pure Dart SIMD Fallback';

  @override
  void applyGain(Float32List buffer, double gain) {
    final len = buffer.length;
    // Bucle desenrollado para optimización de caché del procesador
    int i = 0;
    for (; i + 3 < len; i += 4) {
      buffer[i] *= gain;
      buffer[i + 1] *= gain;
      buffer[i + 2] *= gain;
      buffer[i + 3] *= gain;
    }
    for (; i < len; i++) {
      buffer[i] *= gain;
    }
  }

  @override
  void vectorSum(Float32List a, Float32List b, Float32List out) {
    final lenAB = a.length < b.length ? a.length : b.length;
    final len = lenAB < out.length ? lenAB : out.length;
    if (len <= 0) return;

    int i = 0;
    for (; i + 3 < len; i += 4) {
      out[i] = a[i] + b[i];
      out[i + 1] = a[i + 1] + b[i + 1];
      out[i + 2] = a[i + 2] + b[i + 2];
      out[i + 3] = a[i + 3] + b[i + 3];
    }
    for (; i < len; i++) {
      out[i] = a[i] + b[i];
    }
  }

  @override
  void autoCorrelate(Float32List input, Float32List output) {
    final n = input.length;
    final maxLags = output.length;

    for (int lag = 0; lag < maxLags; lag++) {
      double sum = 0.0;
      final limit = n - lag;
      for (int i = 0; i < limit; i++) {
        sum += input[i] * input[i + lag];
      }
      output[lag] = sum;
    }
  }

  @override
  bool computeNsdf(Float64List input, Float64List nsdfOut, int maxLag) => false;

  @override
  bool processAecNlms({
    required Float32List micIn,
    required Float32List refIn,
    required Float32List out,
    required Float32List weights,
    required Float32List refHistory,
    required Float32List state,
    required int tapCount,
  }) {
    final len = math.min(micIn.length, math.min(refIn.length, out.length));
    if (len <= 0 ||
        tapCount < 16 ||
        weights.length < tapCount ||
        refHistory.length < tapCount * 2 ||
        state.length < 8) {
      return false;
    }

    int head = state[0].toInt();
    if (head < 0 || head >= tapCount) head = 0;
    double refEnergy = state[1].isFinite && state[1] >= 0.0 ? state[1] : 0.0;
    double micPower = state[2].isFinite && state[2] >= 0.0 ? state[2] : 0.0;
    double refPower = state[3].isFinite && state[3] >= 0.0 ? state[3] : 0.0;
    final double stepSize = (state[4].isFinite ? state[4] : 0.5).clamp(
      0.0,
      1.95,
    );
    final double dtdThreshold = (state[5].isFinite ? state[5] : 1.5).clamp(
      0.1,
      16.0,
    );
    final double leakage = (state[6].isFinite ? state[6] : 1e-6).clamp(
      0.0,
      0.01,
    );
    final double decay = 1.0 - leakage;
    double errPower = 0.0;

    for (int n = 0; n < len; n++) {
      final double d = micIn[n].isFinite ? micIn[n] : 0.0;
      final double x = refIn[n].isFinite ? refIn[n] : 0.0;

      head = (head == 0) ? (tapCount - 1) : (head - 1);
      final double xOld = refHistory[head];
      refHistory[head] = x;
      refHistory[head + tapCount] = x;

      refEnergy += (x * x) - (xOld * xOld);
      if (refEnergy < 0.0 || (n & 1023) == 0) {
        double sumE = 0.0;
        for (int k = 0; k < tapCount; k++) {
          final double rx = refHistory[head + k];
          sumE += rx * rx;
        }
        refEnergy = sumE;
      }

      double yHat = 0.0;
      for (int k = 0; k < tapCount; k++) {
        yHat += weights[k] * refHistory[head + k];
      }
      final double e = d - yHat;

      micPower = 0.99 * micPower + 0.01 * (d * d);
      refPower = 0.99 * refPower + 0.01 * (x * x);
      errPower = 0.99 * errPower + 0.01 * (e * e);

      final bool refActive = refEnergy > 1e-7;
      final bool doubleTalk =
          refPower > 1e-7 && micPower > dtdThreshold * refPower;
      if (refActive && !doubleTalk && stepSize > 0.0) {
        final double grad = (stepSize / (refEnergy + 1e-6)) * e;
        for (int k = 0; k < tapCount; k++) {
          final double updated =
              weights[k] * decay + grad * refHistory[head + k];
          weights[k] = updated.clamp(-8.0, 8.0);
        }
      }

      out[n] = e.isFinite ? e : 0.0;
    }

    state[0] = head.toDouble();
    state[1] = refEnergy;
    state[2] = micPower;
    state[3] = refPower;
    state[4] = stepSize;
    state[5] = dtdThreshold;
    state[6] = leakage;
    state[7] = (errPower > 1e-12 && micPower > 1e-12)
        ? 10.0 * math.log(micPower / errPower) / math.ln10
        : 0.0;
    return true;
  }
}
