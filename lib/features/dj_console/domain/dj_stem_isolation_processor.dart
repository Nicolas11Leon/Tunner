import 'dart:math' as math;
import 'dart:typed_data';
import 'dj_deck_biquad_filter_state.dart';
import 'dj_stem_isolation_entity.dart';

/// High-isolation 4-Stem real-time spectral, transient, and mid-side processor.
///
/// Decomposes audio into 4 mutually complementary stems (Bass, Drums, Vocals, Other)
/// using a 4-band Linkwitz-Riley 4th-order (24 dB/oct) crossover network with
/// all-pass phase compensation:
/// - Sub-Bass (< 160 Hz)
/// - Low-Mid (160 Hz - 340 Hz)
/// - Vocal/Formant Mid (340 Hz - 4200 Hz)
/// - Air/Brilliance High (> 4200 Hz)
///
/// Guarantees exact complementary reconstruction (`Bass + Drums + Vocals + Other`)
/// with 0 dB flat magnitude and zero phase cancellation artifacts.
class DjStemIsolationProcessor {
  /// Butterworth Q = 1 / sqrt(2) for flat Linkwitz-Riley 4th-order crossover sum.
  static const double _butterworthQ = 0.7071067811865475;

  /// Sub-bass crossover frequency (Hz): isolates bass fundamentals & kick sub.
  static const double _subBassCrossHz = 160.0;

  /// Low-mid crossover frequency (Hz): separates bass harmonics/warmth from vocal formants.
  static const double _lowMidCrossHz = 340.0;

  /// High crossover frequency (Hz): separates vocal formants from hi-hats/cymbals/air.
  static const double _highCrossHz = 4200.0;

  final int sampleRate;
  final double Function(double) _softLimit;

  // Pre-allocated LR4 crossover biquads (Left / Mono channel)
  final _Lr4Stage _subStageL = _Lr4Stage();
  final _Lr4Stage _lowMidStageL = _Lr4Stage();
  final _Lr4Stage _highStageL = _Lr4Stage();
  final PersistentMonoBiquad _apSubToLowMidL = PersistentMonoBiquad();
  final PersistentMonoBiquad _apSubToHighL = PersistentMonoBiquad();
  final PersistentMonoBiquad _apLowMidToHighL = PersistentMonoBiquad();

  // Pre-allocated LR4 crossover biquads (Right channel for stereo)
  final _Lr4Stage _subStageR = _Lr4Stage();
  final _Lr4Stage _lowMidStageR = _Lr4Stage();
  final _Lr4Stage _highStageR = _Lr4Stage();
  final PersistentMonoBiquad _apSubToLowMidR = PersistentMonoBiquad();
  final PersistentMonoBiquad _apSubToHighR = PersistentMonoBiquad();
  final PersistentMonoBiquad _apLowMidToHighR = PersistentMonoBiquad();

  DjStemIsolationProcessor({
    required this.sampleRate,
    required double Function(double) softLimit,
  }) : _softLimit = softLimit {
    _configureStages();
  }

  void _configureStages() {
    _subStageL.configure(_subBassCrossHz, _butterworthQ, sampleRate);
    _lowMidStageL.configure(_lowMidCrossHz, _butterworthQ, sampleRate);
    _highStageL.configure(_highCrossHz, _butterworthQ, sampleRate);
    _apSubToLowMidL.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _lowMidCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _apSubToHighL.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _apLowMidToHighL.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );

    _subStageR.configure(_subBassCrossHz, _butterworthQ, sampleRate);
    _lowMidStageR.configure(_lowMidCrossHz, _butterworthQ, sampleRate);
    _highStageR.configure(_highCrossHz, _butterworthQ, sampleRate);
    _apSubToLowMidR.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _lowMidCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _apSubToHighR.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
    _apLowMidToHighR.setParams(
      kind: MonoBiquadKind.allpass,
      frequencyHz: _highCrossHz,
      q: _butterworthQ,
      sampleRate: sampleRate,
    );
  }

  void reset() {
    _subStageL.reset();
    _lowMidStageL.reset();
    _highStageL.reset();
    _apSubToLowMidL.reset();
    _apSubToHighL.reset();
    _apLowMidToHighL.reset();
    _subStageR.reset();
    _lowMidStageR.reset();
    _highStageR.reset();
    _apSubToLowMidR.reset();
    _apSubToHighR.reset();
    _apLowMidToHighR.reset();
  }

  /// Applies real-time 4-Stem isolation to a mono [Float32List] buffer.
  Float32List applyStemIsolation(
    Float32List input,
    DjStemIsolationEntity stems,
  ) {
    if (input.isEmpty || stems.isBypass) {
      return Float32List.fromList(input);
    }

    final double gBass = stems.effectiveBassGain;
    final double gDrums = stems.effectiveDrumsGain;
    final double gVocals = stems.effectiveVocalGain;
    final double gMelody = stems.effectiveMelodyGain;

    if (gBass <= 0.0001 &&
        gDrums <= 0.0001 &&
        gVocals <= 0.0001 &&
        gMelody <= 0.0001) {
      return Float32List(input.length);
    }

    reset();

    final output = Float32List(input.length);
    final double sr = sampleRate > 0 ? sampleRate.toDouble() : 44100.0;
    final double dt = 1.0 / sr;

    // Envelope time constants (1.0 ms attack / 25 ms release fast, 15 ms / 100 ms slow)
    final double alphaFastAtt = (dt / (0.0010 + dt)).clamp(0.0001, 1.0);
    final double alphaFastRel = (dt / (0.0250 + dt)).clamp(0.0001, 1.0);
    final double alphaSlowAtt = (dt / (0.0150 + dt)).clamp(0.0001, 1.0);
    final double alphaSlowRel = (dt / (0.1000 + dt)).clamp(0.0001, 1.0);
    final double alphaMaskSmooth = (dt / (0.0030 + dt)).clamp(0.0001, 1.0);

    double fastEnv = 0.0;
    double slowEnv = 0.0;
    double transientMask = 0.0;

    double fastSubEnv = 0.0;
    double slowSubEnv = 0.0;
    double subTransientMask = 0.0;

    double fastHighEnv = 0.0;
    double slowHighEnv = 0.0;
    double highTransientMask = 0.0;

    for (int i = 0; i < input.length; i++) {
      final double x = input[i].isFinite ? input[i] : 0.0;

      // 4-band LR4 crossover with all-pass phase alignment
      final (subRaw, aboveSub) = _subStageL.step(x);
      final double band0 = _apSubToHighL.step(_apSubToLowMidL.step(subRaw));

      final (lowMidRaw, aboveLowMid) = _lowMidStageL.step(aboveSub);
      final double band1 = _apLowMidToHighL.step(lowMidRaw);

      final (band2, band3) = _highStageL.step(aboveLowMid);

      // Percussive transient detection (mid/low-mid)
      final double absPerc = (band1 + band2).abs();
      fastEnv +=
          (absPerc > fastEnv ? alphaFastAtt : alphaFastRel) *
          (absPerc - fastEnv);
      slowEnv +=
          (absPerc > slowEnv ? alphaSlowAtt : alphaSlowRel) *
          (absPerc - slowEnv);
      final double rawTrans = fastEnv > 1e-6
          ? (((fastEnv - 1.35 * slowEnv).clamp(0.0, fastEnv) / fastEnv) * 2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      transientMask += alphaMaskSmooth * (rawTrans - transientMask);

      // Sub-bass kick transient detection
      final double absSub = band0.abs();
      fastSubEnv +=
          (absSub > fastSubEnv ? alphaFastAtt : alphaFastRel) *
          (absSub - fastSubEnv);
      slowSubEnv +=
          (absSub > slowSubEnv ? alphaSlowAtt : alphaSlowRel) *
          (absSub - slowSubEnv);
      final double rawSubTrans = fastSubEnv > 1e-6
          ? (((fastSubEnv - 1.35 * slowSubEnv).clamp(0.0, fastSubEnv) /
                        fastSubEnv) *
                    2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      subTransientMask += alphaMaskSmooth * (rawSubTrans - subTransientMask);

      // High-frequency hi-hat/cymbal transient detection
      final double absHigh = band3.abs();
      fastHighEnv +=
          (absHigh > fastHighEnv ? alphaFastAtt : alphaFastRel) *
          (absHigh - fastHighEnv);
      slowHighEnv +=
          (absHigh > slowHighEnv ? alphaSlowAtt : alphaSlowRel) *
          (absHigh - slowHighEnv);
      final double rawHighTrans = fastHighEnv > 1e-6
          ? (((fastHighEnv - 1.35 * slowHighEnv).clamp(0.0, fastHighEnv) /
                        fastHighEnv) *
                    2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      highTransientMask += alphaMaskSmooth * (rawHighTrans - highTransientMask);

      final double sustainedWeight = 1.0 - transientMask;
      final double subKickFrac = 0.35 * subTransientMask;
      final double highDrumFrac = (0.25 + 0.75 * highTransientMask).clamp(
        0.0,
        1.0,
      );
      final double highSusFrac = 1.0 - highDrumFrac;

      final double bassStem =
          band0 * (1.0 - subKickFrac) + (band1 * sustainedWeight * 0.20);
      final double drumsStem =
          (band0 * subKickFrac) +
          (band1 * transientMask) +
          (band2 * transientMask) +
          (band3 * highDrumFrac);
      final double vocalsStem =
          (band2 * sustainedWeight * 0.85) + (band3 * highSusFrac * 0.25);
      final double otherStem =
          (band1 * sustainedWeight * 0.80) +
          (band2 * sustainedWeight * 0.15) +
          (band3 * highSusFrac * 0.75);

      final double reconstructed =
          (bassStem * gBass) +
          (drumsStem * gDrums) +
          (vocalsStem * gVocals) +
          (otherStem * gMelody);

      output[i] = _softLimit(reconstructed);
    }

    return output;
  }

  /// Applies real-time stereo 4-Stem isolation with Mid-Side center-channel vocal focus.
  ({Float32List left, Float32List right}) applyStemIsolationStereo({
    required Float32List left,
    required Float32List right,
    required DjStemIsolationEntity stems,
  }) {
    final int len = math.min(left.length, right.length);
    if (len == 0 || stems.isBypass) {
      return (
        left: Float32List.fromList(left),
        right: Float32List.fromList(right),
      );
    }

    final double gBass = stems.effectiveBassGain;
    final double gDrums = stems.effectiveDrumsGain;
    final double gVocals = stems.effectiveVocalGain;
    final double gMelody = stems.effectiveMelodyGain;

    if (gBass <= 0.0001 &&
        gDrums <= 0.0001 &&
        gVocals <= 0.0001 &&
        gMelody <= 0.0001) {
      return (left: Float32List(len), right: Float32List(len));
    }

    reset();

    final outL = Float32List(len);
    final outR = Float32List(len);
    final double sr = sampleRate > 0 ? sampleRate.toDouble() : 44100.0;
    final double dt = 1.0 / sr;

    final double alphaFastAtt = (dt / (0.0010 + dt)).clamp(0.0001, 1.0);
    final double alphaFastRel = (dt / (0.0250 + dt)).clamp(0.0001, 1.0);
    final double alphaSlowAtt = (dt / (0.0150 + dt)).clamp(0.0001, 1.0);
    final double alphaSlowRel = (dt / (0.1000 + dt)).clamp(0.0001, 1.0);
    final double alphaMaskSmooth = (dt / (0.0030 + dt)).clamp(0.0001, 1.0);
    final double alphaMsEnv = (dt / (0.0150 + dt)).clamp(0.0001, 1.0);

    double fastEnv = 0.0;
    double slowEnv = 0.0;
    double transientMask = 0.0;
    double fastSubEnv = 0.0;
    double slowSubEnv = 0.0;
    double subTransientMask = 0.0;
    double fastHighEnv = 0.0;
    double slowHighEnv = 0.0;
    double highTransientMask = 0.0;
    double midEnv = 0.0;
    double sideEnv = 0.0;

    for (int i = 0; i < len; i++) {
      final double xl = left[i].isFinite ? left[i] : 0.0;
      final double xr = right[i].isFinite ? right[i] : 0.0;

      final (subRawL, aboveSubL) = _subStageL.step(xl);
      final double b0L = _apSubToHighL.step(_apSubToLowMidL.step(subRawL));
      final (lowMidRawL, aboveLowMidL) = _lowMidStageL.step(aboveSubL);
      final double b1L = _apLowMidToHighL.step(lowMidRawL);
      final (b2L, b3L) = _highStageL.step(aboveLowMidL);

      final (subRawR, aboveSubR) = _subStageR.step(xr);
      final double b0R = _apSubToHighR.step(_apSubToLowMidR.step(subRawR));
      final (lowMidRawR, aboveLowMidR) = _lowMidStageR.step(aboveSubR);
      final double b1R = _apLowMidToHighR.step(lowMidRawR);
      final (b2R, b3R) = _highStageR.step(aboveLowMidR);

      final double absPerc = 0.5 * ((b1L + b2L).abs() + (b1R + b2R).abs());
      fastEnv +=
          (absPerc > fastEnv ? alphaFastAtt : alphaFastRel) *
          (absPerc - fastEnv);
      slowEnv +=
          (absPerc > slowEnv ? alphaSlowAtt : alphaSlowRel) *
          (absPerc - slowEnv);
      final double rawTrans = fastEnv > 1e-6
          ? (((fastEnv - 1.35 * slowEnv).clamp(0.0, fastEnv) / fastEnv) * 2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      transientMask += alphaMaskSmooth * (rawTrans - transientMask);

      final double absSub = 0.5 * (b0L.abs() + b0R.abs());
      fastSubEnv +=
          (absSub > fastSubEnv ? alphaFastAtt : alphaFastRel) *
          (absSub - fastSubEnv);
      slowSubEnv +=
          (absSub > slowSubEnv ? alphaSlowAtt : alphaSlowRel) *
          (absSub - slowSubEnv);
      final double rawSubTrans = fastSubEnv > 1e-6
          ? (((fastSubEnv - 1.35 * slowSubEnv).clamp(0.0, fastSubEnv) /
                        fastSubEnv) *
                    2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      subTransientMask += alphaMaskSmooth * (rawSubTrans - subTransientMask);

      final double absHigh = 0.5 * (b3L.abs() + b3R.abs());
      fastHighEnv +=
          (absHigh > fastHighEnv ? alphaFastAtt : alphaFastRel) *
          (absHigh - fastHighEnv);
      slowHighEnv +=
          (absHigh > slowHighEnv ? alphaSlowAtt : alphaSlowRel) *
          (absHigh - slowHighEnv);
      final double rawHighTrans = fastHighEnv > 1e-6
          ? (((fastHighEnv - 1.35 * slowHighEnv).clamp(0.0, fastHighEnv) /
                        fastHighEnv) *
                    2.0)
                .clamp(0.0, 1.0)
          : 0.0;
      highTransientMask += alphaMaskSmooth * (rawHighTrans - highTransientMask);

      final double sustainedWeight = 1.0 - transientMask;
      final double subKickFrac = 0.35 * subTransientMask;
      final double highDrumFrac = (0.25 + 0.75 * highTransientMask).clamp(
        0.0,
        1.0,
      );
      final double highSusFrac = 1.0 - highDrumFrac;

      // Mid-Side center-channel vocal isolation on sustained vocal band (340 - 4200 Hz)
      final double sus2L = b2L * sustainedWeight;
      final double sus2R = b2R * sustainedWeight;
      final double mid2 = 0.5 * (sus2L + sus2R);
      final double side2 = 0.5 * (sus2L - sus2R);
      midEnv += alphaMsEnv * (mid2.abs() - midEnv);
      sideEnv += alphaMsEnv * (side2.abs() - sideEnv);
      final double centerDom = (midEnv / (midEnv + 1.5 * sideEnv + 1e-6)).clamp(
        0.0,
        1.0,
      );

      final double vocal2 = mid2 * centerDom;
      final double other2L = mid2 * (1.0 - centerDom) + side2;
      final double other2R = mid2 * (1.0 - centerDom) - side2;

      final double bassL =
          b0L * (1.0 - subKickFrac) + (b1L * sustainedWeight * 0.20);
      final double bassR =
          b0R * (1.0 - subKickFrac) + (b1R * sustainedWeight * 0.20);

      final double drumsL =
          (b0L * subKickFrac) +
          (b1L * transientMask) +
          (b2L * transientMask) +
          (b3L * highDrumFrac);
      final double drumsR =
          (b0R * subKickFrac) +
          (b1R * transientMask) +
          (b2R * transientMask) +
          (b3R * highDrumFrac);

      final double vocalsL = vocal2 + (b3L * highSusFrac * 0.20 * centerDom);
      final double vocalsR = vocal2 + (b3R * highSusFrac * 0.20 * centerDom);

      final double otherL =
          (b1L * sustainedWeight * 0.80) +
          other2L +
          (b3L * highSusFrac * (1.0 - 0.20 * centerDom));
      final double otherR =
          (b1R * sustainedWeight * 0.80) +
          other2R +
          (b3R * highSusFrac * (1.0 - 0.20 * centerDom));

      outL[i] = _softLimit(
        (bassL * gBass) +
            (drumsL * gDrums) +
            (vocalsL * gVocals) +
            (otherL * gMelody),
      );
      outR[i] = _softLimit(
        (bassR * gBass) +
            (drumsR * gDrums) +
            (vocalsR * gVocals) +
            (otherR * gMelody),
      );
    }

    return (left: outL, right: outR);
  }
}

/// Cascaded 4th-order Linkwitz-Riley (24 dB/oct) crossover stage.
class _Lr4Stage {
  final PersistentMonoBiquad _lpA = PersistentMonoBiquad();
  final PersistentMonoBiquad _lpB = PersistentMonoBiquad();
  final PersistentMonoBiquad _hpA = PersistentMonoBiquad();
  final PersistentMonoBiquad _hpB = PersistentMonoBiquad();

  void configure(double freqHz, double q, int sampleRate) {
    _lpA.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: freqHz,
      q: q,
      sampleRate: sampleRate,
    );
    _lpB.setParams(
      kind: MonoBiquadKind.lowpass,
      frequencyHz: freqHz,
      q: q,
      sampleRate: sampleRate,
    );
    _hpA.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: freqHz,
      q: q,
      sampleRate: sampleRate,
    );
    _hpB.setParams(
      kind: MonoBiquadKind.highpass,
      frequencyHz: freqHz,
      q: q,
      sampleRate: sampleRate,
    );
  }

  (double low, double high) step(double x) {
    final double low = _lpB.step(_lpA.step(x));
    final double high = _hpB.step(_hpA.step(x));
    return (low, high);
  }

  void reset() {
    _lpA.reset();
    _lpB.reset();
    _hpA.reset();
    _hpB.reset();
  }
}
