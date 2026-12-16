import 'dart:math' as math;
import 'dart:typed_data';

import 'instrument_acoustic_filter.dart';

/// Cascada de filtros Butterworth de segundo orden; estado constante por flujo.
class InstrumentBandpassFilter {
  _Biquad? _high;
  _Biquad? _low;

  /// Un rango inválido o no representable a la frecuencia efectiva omite la banda.
  void configure(InstrumentAcousticFilterConfig config, int sampleRate) {
    _high = null;
    _low = null;
    final low = config.minFrequencyHz;
    final high = config.maxFrequencyHz;
    if (!config.enabled ||
        sampleRate <= 0 ||
        !low.isFinite ||
        !high.isFinite ||
        low <= 0 ||
        low >= high ||
        high >= sampleRate / 2) {
      return;
    }
    _high = _Biquad(sampleRate.toDouble(), low, highPass: true);
    _low = _Biquad(sampleRate.toDouble(), high, highPass: false);
  }

  void process(Float64List samples) {
    final high = _high;
    final low = _low;
    if (high == null || low == null) return;
    for (var i = 0; i < samples.length; i++) {
      samples[i] = low.process(high.process(samples[i]));
    }
  }

  /// Borra memoria de estado de los biquads sin reconstruir coeficientes.
  void reset() {
    _high?.reset();
    _low?.reset();
  }
}

/// Coeficientes W3C Audio EQ Cookbook, Q=1/sqrt(2) (Butterworth).
class _Biquad {
  late final double b0, b1, b2, a1, a2;
  double z1 = 0, z2 = 0;

  _Biquad(double sampleRate, double cutoff, {required bool highPass}) {
    final omega = 2 * math.pi * cutoff / sampleRate;
    final cosine = math.cos(omega);
    final alpha = math.sin(omega) / math.sqrt(2);
    final a0 = 1 + alpha;
    b0 = (highPass ? 1 + cosine : 1 - cosine) / (2 * a0);
    b1 = (highPass ? -(1 + cosine) : 1 - cosine) / a0;
    b2 = b0;
    a1 = -2 * cosine / a0;
    a2 = (1 - alpha) / a0;
  }

  double process(double input) {
    final output = b0 * input + z1;
    z1 = b1 * input - a1 * output + z2;
    z2 = b2 * input - a2 * output;
    return output;
  }

  void reset() {
    z1 = 0;
    z2 = 0;
  }
}
