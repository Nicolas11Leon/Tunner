import 'dart:math' as math;
import 'dart:typed_data';

/// Stereo BBD (Bucket-Brigade Delay) Chorus / Flanger processor with
/// quadrature LFO modulation, linear delay interpolation, and feedback.
class StereoBbdChorusFlanger {
  static const int _bufferSize = 2048;

  final double sampleRate;
  double rateHz;
  double depth; // [0.0, 1.0]
  double feedback; // [-0.9, 0.9]
  double mix; // [0.0, 1.0]
  bool isFlangerMode;

  final Float64List _delayL = Float64List(_bufferSize);
  final Float64List _delayR = Float64List(_bufferSize);
  int _writeIdx = 0;
  double _lfoPhase = 0.0;

  StereoBbdChorusFlanger({
    this.sampleRate = 48000.0,
    double rateHz = 0.6,
    double depth = 0.65,
    double feedback = 0.2,
    double mix = 0.5,
    this.isFlangerMode = false,
  }) : rateHz = rateHz.clamp(0.05, 10.0),
       depth = depth.clamp(0.0, 1.0),
       feedback = feedback.clamp(-0.9, 0.9),
       mix = mix.clamp(0.0, 1.0);

  ({double left, double right}) processSample(double inL, double inR) {
    final safeL = inL.isFinite ? inL : 0.0;
    final safeR = inR.isFinite ? inR : 0.0;

    final baseDelayMs = isFlangerMode ? 2.2 : 12.0;
    final sweepMs = isFlangerMode ? 1.8 : 6.0;

    final lfoL = math.sin(2.0 * math.pi * _lfoPhase);
    final lfoR = math.cos(
      2.0 * math.pi * _lfoPhase,
    ); // 90-deg stereo quadrature
    _lfoPhase = (_lfoPhase + (rateHz / sampleRate)) % 1.0;

    final delaySamplesL =
        ((baseDelayMs + (lfoL * sweepMs * depth)) * 0.001 * sampleRate).clamp(
          1.0,
          (_bufferSize - 4).toDouble(),
        );
    final delaySamplesR =
        ((baseDelayMs + (lfoR * sweepMs * depth)) * 0.001 * sampleRate).clamp(
          1.0,
          (_bufferSize - 4).toDouble(),
        );

    final wetL = _readInterpolated(_delayL, delaySamplesL);
    final wetR = _readInterpolated(_delayR, delaySamplesR);

    _delayL[_writeIdx] = (safeL + (wetL * feedback)).clamp(-2.0, 2.0);
    _delayR[_writeIdx] = (safeR + (wetR * feedback)).clamp(-2.0, 2.0);
    _writeIdx = (_writeIdx + 1) % _bufferSize;

    return (
      left: (safeL * (1.0 - mix)) + (wetL * mix),
      right: (safeR * (1.0 - mix)) + (wetR * mix),
    );
  }

  double _readInterpolated(Float64List buf, double delaySamples) {
    final readPos = _writeIdx - delaySamples;
    final wrapped = readPos < 0 ? readPos + _bufferSize : readPos;
    final i0 = wrapped.floor() % _bufferSize;
    final i1 = (i0 + 1) % _bufferSize;
    final frac = wrapped - wrapped.floorToDouble();
    return buf[i0] + ((buf[i1] - buf[i0]) * frac);
  }
}
