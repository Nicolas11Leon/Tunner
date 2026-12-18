import 'dart:math' as math;

/// 2x oversampled analog tube/overdrive saturator minimizing digital aliasing
/// via linear upsampling, asymmetric soft-clipping (`tanh`), and half-band averaging.
class AnalogSaturator2x {
  double drive; // [1.0, 12.0]
  double mix; // [0.0, 1.0]
  double bias; // asymmetric even-harmonic tube bias [-0.3, +0.3]
  double _prevInput = 0.0;
  double _prevShaped = 0.0;

  AnalogSaturator2x({double drive = 2.5, double mix = 1.0, double bias = 0.08})
    : drive = drive.clamp(1.0, 12.0),
      mix = mix.clamp(0.0, 1.0),
      bias = bias.clamp(-0.3, 0.3);

  static double _tanh(double x) {
    final e2x = math.exp((2.0 * x).clamp(-20.0, 20.0));
    return (e2x - 1.0) / (e2x + 1.0);
  }

  double _waveshape(double x) {
    final pre = (x * drive) + bias;
    final wet = _tanh(pre) - _tanh(bias);
    return wet / math.max(1.0, _tanh(drive));
  }

  double processSample(double input) {
    final safeIn = input.isFinite ? input : 0.0;
    // 2x linear upsample midpoint
    final mid = 0.5 * (_prevInput + safeIn);
    _prevInput = safeIn;

    final s0 = _waveshape(mid);
    final s1 = _waveshape(safeIn);

    // 2x boxcar/half-band decimation filter
    final downsampled = 0.25 * _prevShaped + 0.5 * s0 + 0.25 * s1;
    _prevShaped = s1;

    return (safeIn * (1.0 - mix)) + (downsampled * mix);
  }

  void processBlock(List<double> buffer) {
    for (int i = 0; i < buffer.length; i++) {
      buffer[i] = processSample(buffer[i]);
    }
  }
}
