import 'dart:math' as math;

/// Discrete musical metric divisions for beat-synced delay.
enum DjDelayDivision {
  halfBeat(0.5, '1/2'),
  quarterBeat(0.25, '1/4'),
  eighthBeat(0.125, '1/8'),
  sixteenthBeat(0.0625, '1/16');

  final double factor;
  final String label;
  const DjDelayDivision(this.factor, this.label);

  static const DjDelayDivision half = DjDelayDivision.halfBeat;
  static const DjDelayDivision quarter = DjDelayDivision.quarterBeat;
  static const DjDelayDivision eighth = DjDelayDivision.eighthBeat;
  static const DjDelayDivision sixteenth = DjDelayDivision.sixteenthBeat;
}

/// Supported BPM-synced Beat FX algorithms mirroring C11 `TunnerBeatFxType`.
enum DjBeatFxType {
  none(0, 'NONE'),
  echo(1, 'ECHO'),
  flanger(2, 'FLANGER'),
  phaser(3, 'PHASER'),
  gater(4, 'GATER'),
  vinylBrake(5, 'VINYL BRAKE');

  final int nativeId;
  final String label;
  const DjBeatFxType(this.nativeId, this.label);
}

/// Rhythmic beat divisions for BPM-synced Beat FX (including dotted and triplet).
enum DjBeatFxDivision {
  eighthBeat(0.125, '1/8'),
  quarterBeat(0.25, '1/4'),
  halfTriplet(1.0 / 3.0, '1/2T'),
  quarterDotted(0.375, '1/4.'),
  halfBeat(0.5, '1/2'),
  halfDotted(0.75, '1/2.'),
  oneBeat(1.0, '1'),
  twoBeats(2.0, '2'),
  fourBeats(4.0, '4');

  final double factor;
  final String label;
  const DjBeatFxDivision(this.factor, this.label);
}

/// Pure Dart immutable representation of channel performance effects (Dual Bipolar Filter & Beat Delay).
class DjChannelFxEntity {
  /// Bipolar filter position in range [-1.0, 1.0].
  /// -1.0 = Max Low-Pass (muffled bass cut), 0.0 = Neutral Bypass, +1.0 = Max High-Pass (bass cut).
  final double filterPosition;

  /// Whether the beat-synced delay unit is currently engaged.
  final bool isDelayActive;

  /// Delay metric division relative to 1 beat.
  final DjDelayDivision delayDivision;

  /// Delay feedback coefficient in range [0.0, 0.8].
  final double delayFeedback;

  /// Delay wet mix amount in range [0.0, 1.0].
  final double delayDryWet;

  /// Stereo reverb aux send amount in range [0.0, 1.0].
  final double reverbSend;

  /// Soft-crossfaded bypass states for EQ and bipolar filter.
  final bool isEqBypassed;
  final bool isFilterBypassed;

  /// BPM-synced Beat FX unit state.
  final DjBeatFxType beatFxType;
  final bool isBeatFxActive;
  final DjBeatFxDivision beatFxDivision;
  final double beatFxDryWet;
  final double beatFxParam;

  const DjChannelFxEntity({
    this.filterPosition = 0.0,
    this.isDelayActive = false,
    this.delayDivision = DjDelayDivision.quarterBeat,
    this.delayFeedback = 0.40,
    this.delayDryWet = 0.35,
    this.reverbSend = 0.0,
    this.isEqBypassed = false,
    this.isFilterBypassed = false,
    this.beatFxType = DjBeatFxType.echo,
    this.isBeatFxActive = false,
    this.beatFxDivision = DjBeatFxDivision.halfBeat,
    this.beatFxDryWet = 0.50,
    this.beatFxParam = 0.45,
  }) : assert(
         filterPosition >= -1.0 && filterPosition <= 1.0,
         'Filter position must be in [-1.0, 1.0]',
       );

  /// Computes the effective cutoff frequency in Hertz according to the bipolar position.
  ///
  /// Neutral (0.0): Returns 20000.0 (indicating filter bypass).
  /// Low-Pass (< 0.0): 20000 Hz down to 60 Hz.
  /// High-Pass (> 0.0): 20 Hz up to 12000 Hz.
  double get cutoffFrequencyHz {
    if (filterPosition.abs() < 0.001) return 20000.0; // Bypass

    if (filterPosition < 0.0) {
      // Low-Pass mode: k in [-1.0, 0.0)
      // fc(k) = 20000 * 10^(2.52 * k) -> at k = -1.0, fc ≈ 60 Hz; at k = 0, fc = 20000 Hz.
      final exponent = 2.52 * filterPosition;
      return (20000.0 * math.pow(10.0, exponent)).clamp(60.0, 20000.0);
    } else {
      // High-Pass mode: k in (0.0, 1.0]
      // fc(k) = 20 * 10^(2.78 * k) -> at k = 0, fc = 20 Hz; at k = 1.0, fc ≈ 12000 Hz.
      final exponent = 2.78 * filterPosition;
      return (20.0 * math.pow(10.0, exponent)).clamp(20.0, 12000.0);
    }
  }

  bool get isLowPassMode => filterPosition < -0.001;
  bool get isHighPassMode => filterPosition > 0.001;

  /// Duration of the active delay division at [bpm], independent of the
  /// sample rate of whoever plays it.
  double calculateDelaySeconds({required double bpm}) {
    final effectiveBpm = bpm > 0 ? bpm : 120.0;
    return (60.0 / effectiveBpm) * delayDivision.factor;
  }

  /// Calculates the exact number of delay samples based on active tempo (BPM) and sample rate.
  int calculateDelaySamples({required double bpm, int sampleRate = 44100}) {
    return (calculateDelaySeconds(bpm: bpm) * sampleRate).round();
  }

  /// Positional overload for convenience in DSP loops.
  int calculateDelaySamplesPositional(int sampleRate, double bpm) {
    return calculateDelaySamples(bpm: bpm, sampleRate: sampleRate);
  }

  /// Period in milliseconds for the active Beat FX division at [bpm].
  double calculateBeatFxPeriodMs({required double bpm}) {
    final effectiveBpm = bpm > 0 ? bpm : 120.0;
    return (60000.0 / effectiveBpm) * beatFxDivision.factor;
  }

  /// Exact number of samples for the active Beat FX division at [bpm].
  int calculateBeatFxSamples({required double bpm, int sampleRate = 48000}) {
    final periodMs = calculateBeatFxPeriodMs(bpm: bpm);
    return ((periodMs * 0.001) * sampleRate).round().clamp(1, 262143);
  }

  /// LFO frequency in Hertz synchronized to [bpm] and [beatFxDivision].
  double calculateBeatFxLfoHz({required double bpm}) {
    final effectiveBpm = bpm > 0 ? bpm : 120.0;
    return (effectiveBpm / 60.0) / beatFxDivision.factor;
  }

  DjChannelFxEntity copyWith({
    double? filterPosition,
    bool? isDelayActive,
    DjDelayDivision? delayDivision,
    double? delayFeedback,
    double? delayDryWet,
    double? reverbSend,
    bool? isEqBypassed,
    bool? isFilterBypassed,
    DjBeatFxType? beatFxType,
    bool? isBeatFxActive,
    DjBeatFxDivision? beatFxDivision,
    double? beatFxDryWet,
    double? beatFxParam,
  }) {
    return DjChannelFxEntity(
      filterPosition: (filterPosition ?? this.filterPosition).clamp(-1.0, 1.0),
      isDelayActive: isDelayActive ?? this.isDelayActive,
      delayDivision: delayDivision ?? this.delayDivision,
      delayFeedback: (delayFeedback ?? this.delayFeedback).clamp(0.0, 0.8),
      delayDryWet: (delayDryWet ?? this.delayDryWet).clamp(0.0, 1.0),
      reverbSend: (reverbSend ?? this.reverbSend).clamp(0.0, 1.0),
      isEqBypassed: isEqBypassed ?? this.isEqBypassed,
      isFilterBypassed: isFilterBypassed ?? this.isFilterBypassed,
      beatFxType: beatFxType ?? this.beatFxType,
      isBeatFxActive: isBeatFxActive ?? this.isBeatFxActive,
      beatFxDivision: beatFxDivision ?? this.beatFxDivision,
      beatFxDryWet: (beatFxDryWet ?? this.beatFxDryWet).clamp(0.0, 1.0),
      beatFxParam: (beatFxParam ?? this.beatFxParam).clamp(0.0, 1.0),
    );
  }
}
