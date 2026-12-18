import 'dart:math' as math;
import 'dart:typed_data';

enum MonoBiquadKind { lowpass, highpass, allpass }

/// Filtro biquad monoaural Direct Form II Transposed con estado persistente entre bloques.
class PersistentMonoBiquad {
  double b0 = 1.0;
  double b1 = 0.0;
  double b2 = 0.0;
  double a1 = 0.0;
  double a2 = 0.0;
  double z1 = 0.0;
  double z2 = 0.0;

  void setParams({
    required MonoBiquadKind kind,
    required double frequencyHz,
    required double q,
    required int sampleRate,
  }) {
    final double sr = sampleRate > 0 ? sampleRate.toDouble() : 44100.0;
    final double fc = frequencyHz.clamp(10.0, sr * 0.495);
    final double safeQ = q.clamp(0.1, 20.0);
    final double w0 = 2.0 * math.pi * fc / sr;
    final double cosW0 = math.cos(w0);
    final double sinW0 = math.sin(w0);
    final double alpha = sinW0 / (2.0 * safeQ);

    double nb0 = 1.0;
    double nb1 = 0.0;
    double nb2 = 0.0;
    double na0 = 1.0;
    double na1 = 0.0;
    double na2 = 0.0;

    switch (kind) {
      case MonoBiquadKind.lowpass:
        nb0 = (1.0 - cosW0) * 0.5;
        nb1 = 1.0 - cosW0;
        nb2 = (1.0 - cosW0) * 0.5;
        na0 = 1.0 + alpha;
        na1 = -2.0 * cosW0;
        na2 = 1.0 - alpha;
        break;
      case MonoBiquadKind.highpass:
        nb0 = (1.0 + cosW0) * 0.5;
        nb1 = -(1.0 + cosW0);
        nb2 = (1.0 + cosW0) * 0.5;
        na0 = 1.0 + alpha;
        na1 = -2.0 * cosW0;
        na2 = 1.0 - alpha;
        break;
      case MonoBiquadKind.allpass:
        nb0 = 1.0 - alpha;
        nb1 = -2.0 * cosW0;
        nb2 = 1.0 + alpha;
        na0 = 1.0 + alpha;
        na1 = -2.0 * cosW0;
        na2 = 1.0 - alpha;
        break;
    }

    if (na0.abs() > 1e-12) {
      final double invA0 = 1.0 / na0;
      b0 = nb0 * invA0;
      b1 = nb1 * invA0;
      b2 = nb2 * invA0;
      a1 = na1 * invA0;
      a2 = na2 * invA0;
    }
    // Se preserva z1/z2 para garantizar continuidad de fase al actualizar en caliente.
  }

  double step(double x) {
    final double cx = x.isFinite ? x : 0.0;
    final double y = b0 * cx + z1;
    z1 = b1 * cx - a1 * y + z2;
    z2 = b2 * cx - a2 * y;
    return y;
  }

  void reset() {
    z1 = 0.0;
    z2 = 0.0;
  }
}

/// Estado persistente de EQ Linkwitz-Riley (LR4) y filtro bipolar por deck.
class DjDeckBiquadFilterState {
  static const double _butterworthQ = 0.7071067811865475;
  static const double _lowCrossHz = 250.0;
  static const double _highCrossHz = 2500.0;

  final int sampleRate;
  final PersistentMonoBiquad _lp1a = PersistentMonoBiquad();
  final PersistentMonoBiquad _lp1b = PersistentMonoBiquad();
  final PersistentMonoBiquad _hp1a = PersistentMonoBiquad();
  final PersistentMonoBiquad _hp1b = PersistentMonoBiquad();
  final PersistentMonoBiquad _lp2a = PersistentMonoBiquad();
  final PersistentMonoBiquad _lp2b = PersistentMonoBiquad();
  final PersistentMonoBiquad _hp2a = PersistentMonoBiquad();
  final PersistentMonoBiquad _hp2b = PersistentMonoBiquad();
  final PersistentMonoBiquad _lowAp2 = PersistentMonoBiquad();
  final PersistentMonoBiquad _bipolar = PersistentMonoBiquad();

  double _lastFilterPos = 0.0;
  bool _eqBypassed = false;
  double _eqMix = 1.0;
  double _eqTarget = 1.0;
  double _eqStep = 0.0;
  int _eqRem = 0;

  bool _filterBypassed = true;
  double _filterMix = 0.0;
  double _filterTarget = 0.0;
  double _filterStep = 0.0;
  int _filterRem = 0;

  DjDeckBiquadFilterState({required this.sampleRate}) {
    _lp1a.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: _lowCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _lp1b.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: _lowCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _hp1a.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: _lowCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _hp1b.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: _lowCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );

    _lp2a.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _lp2b.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _hp2a.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _hp2b.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );

    _lowAp2.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
  }

  void setEqBypass(bool bypassed, {double rampMs = 5.0}) {
    if (_eqBypassed == bypassed) return;
    _eqBypassed = bypassed;
    final double target = bypassed ? 0.0 : 1.0;
    _eqTarget = target;
    final int samples = (rampMs * 0.001 * sampleRate).round().clamp(1, 48000);
    _eqStep = (target - _eqMix) / samples;
    _eqRem = samples;
  }

  Float32List process3BandEq(
    Float32List input, {
    required double eqLow,
    required double eqMid,
    required double eqHigh,
    bool? bypassed,
  }) {
    if (input.isEmpty) return Float32List(0);
    if (bypassed != null) {
      setEqBypass(bypassed);
    }

    final int len = input.length;
    if (!_eqBypassed &&
        _eqRem == 0 &&
        eqLow <= 0.0001 &&
        eqMid <= 0.0001 &&
        eqHigh <= 0.0001) {
      return Float32List(len);
    }

    final bool isFlat =
        (eqLow - 1.0).abs() < 0.001 &&
        (eqMid - 1.0).abs() < 0.001 &&
        (eqHigh - 1.0).abs() < 0.001;
    if (isFlat && _eqRem == 0 && !_eqBypassed) {
      return Float32List.fromList(input);
    }

    final Float32List output = Float32List(len);
    for (int i = 0; i < len; i++) {
      final double x = input[i];
      final double lowRaw = _lp1b.step(_lp1a.step(x));
      final double mh = _hp1b.step(_hp1a.step(x));
      final double low = _lowAp2.step(lowRaw);
      final double mid = _lp2b.step(_lp2a.step(mh));
      final double high = _hp2b.step(_hp2a.step(mh));

      final double wet = (low * eqLow) + (mid * eqMid) + (high * eqHigh);
      if (_eqRem > 0) {
        _eqMix += _eqStep;
        _eqRem--;
        if (_eqRem == 0) _eqMix = _eqTarget;
      }
      output[i] = x * (1.0 - _eqMix) + wet * _eqMix;
    }
    return output;
  }

  Float32List processBipolarFilter(
    Float32List input,
    double position, {
    bool bypassed = false,
    double rampMs = 5.0,
  }) {
    if (input.isEmpty) return Float32List(0);
    final double clampedPos = position.clamp(-1.0, 1.0);
    final bool shouldBypass = bypassed || clampedPos.abs() <= 0.001;

    if (shouldBypass &&
        _filterBypassed &&
        _filterRem == 0 &&
        _filterMix <= 0.0) {
      return Float32List.fromList(input);
    }

    if (!shouldBypass && (clampedPos - _lastFilterPos).abs() > 1e-5) {
      _lastFilterPos = clampedPos;
      if (clampedPos < 0.0) {
        final double cutoff = (20000.0 * math.pow(10.0, 2.52 * clampedPos))
            .clamp(60.0, 20000.0);
        _bipolar.setParams(
          kind: MonoBiquadKind.lowpass,
          frequencyHz: cutoff,
          q: 1.0,
          sampleRate: sampleRate,
        );
      } else {
        final double cutoff = (20.0 * math.pow(10.0, 2.78 * clampedPos)).clamp(
          20.0,
          12000.0,
        );
        _bipolar.setParams(
          kind: MonoBiquadKind.highpass,
          frequencyHz: cutoff,
          q: 1.0,
          sampleRate: sampleRate,
        );
      }
    }

    if (_filterBypassed != shouldBypass) {
      _filterBypassed = shouldBypass;
      final double target = shouldBypass ? 0.0 : 1.0;
      _filterTarget = target;
      // Si se inicia directo con filtro sin haber estado activo antes, entra sin fade-in de retardo.
      if (!shouldBypass &&
          _lastFilterPos == clampedPos &&
          _filterMix == 0.0 &&
          _filterRem == 0 &&
          rampMs == 0.0) {
        _filterMix = 1.0;
      } else if (shouldBypass || _filterMix > 0.0 || _filterRem > 0) {
        final int samples = (rampMs * 0.001 * sampleRate).round().clamp(
          1,
          48000,
        );
        _filterStep = (target - _filterMix) / samples;
        _filterRem = samples;
      } else {
        _filterMix = target;
      }
    }

    final Float32List output = Float32List(input.length);
    for (int i = 0; i < input.length; i++) {
      final double dry = input[i];
      final double wet = _bipolar.step(dry);
      if (_filterRem > 0) {
        _filterMix += _filterStep;
        _filterRem--;
        if (_filterRem == 0) _filterMix = _filterTarget;
      }
      output[i] = dry * (1.0 - _filterMix) + wet * _filterMix;
    }
    return output;
  }

  void reset() {
    _lp1a.reset();
    _lp1b.reset();
    _hp1a.reset();
    _hp1b.reset();
    _lp2a.reset();
    _lp2b.reset();
    _hp2a.reset();
    _hp2b.reset();
    _lowAp2.reset();
    _bipolar.reset();
    _lastFilterPos = 0.0;
    _eqBypassed = false;
    _eqMix = 1.0;
    _eqTarget = 1.0;
    _eqRem = 0;
    _filterBypassed = true;
    _filterMix = 0.0;
    _filterTarget = 0.0;
    _filterRem = 0;
  }
}

/// Circular delay line with persistent ring buffer and bounded feedback for glitch-free block processing.
class StatefulDelayLine {
  final int maxDelaySamples;
  late final Float32List _buffer;
  int _writeIndex = 0;

  StatefulDelayLine({this.maxDelaySamples = 88200}) {
    _buffer = Float32List(maxDelaySamples);
  }

  Float32List process({
    required Float32List input,
    required int delaySamples,
    double feedback = 0.40,
    double dryWet = 0.50,
  }) {
    if (input.isEmpty) return Float32List(0);
    if (delaySamples <= 0) return Float32List.fromList(input);

    final safeDelay = delaySamples.clamp(1, maxDelaySamples - 1);
    final safeFeedback = feedback.clamp(0.0, 0.85);
    final safeDryWet = dryWet.clamp(0.0, 1.0);
    final len = input.length;
    final output = Float32List(len);

    for (int i = 0; i < len; i++) {
      final dry = input[i];
      int readIndex = _writeIndex - safeDelay;
      if (readIndex < 0) readIndex += maxDelaySamples;

      final delayed = _buffer[readIndex];
      _buffer[_writeIndex] = dry + delayed * safeFeedback;
      _writeIndex = (_writeIndex + 1) % maxDelaySamples;

      output[i] = dry * (1.0 - safeDryWet) + delayed * safeDryWet;
    }

    return output;
  }

  void reset() {
    _buffer.fillRange(0, _buffer.length, 0.0);
    _writeIndex = 0;
  }
}
