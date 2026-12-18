import 'dart:math' as math;

/// Supported LFO modulation waveforms.
enum LfoWaveform { sine, triangle, sawtooth, square, sampleAndHold }

/// Rhythmic division relative to master BPM for tempo-synced LFOs.
enum LfoSyncDivision {
  whole(0.25, '1/1'),
  half(0.5, '1/2'),
  quarter(1.0, '1/4'),
  eighth(2.0, '1/8'),
  sixteenth(4.0, '1/16'),
  tripletEighth(3.0, '1/8T');

  final double cyclesPerQuarter;
  final String label;

  const LfoSyncDivision(this.cyclesPerQuarter, this.label);
}

/// Deterministic, allocation-free BPM-synced LFO for real-time modulation of
/// filter cutoff, pitch vibrato, and amplitude tremolo.
class BpmSyncedLfoModule {
  LfoWaveform waveform;
  LfoSyncDivision division;
  double bpm;
  double depth; // [0.0, 1.0]
  double phaseOffset; // [0.0, 1.0)
  double _phase = 0.0;
  double _heldRandom = 0.0;
  int _rngState = 0x5A17C0DE;

  BpmSyncedLfoModule({
    this.waveform = LfoWaveform.sine,
    this.division = LfoSyncDivision.quarter,
    double bpm = 120.0,
    double depth = 1.0,
    this.phaseOffset = 0.0,
  }) : bpm = bpm.clamp(20.0, 300.0),
       depth = depth.clamp(0.0, 1.0);

  /// Frequency in Hz derived from [bpm] and [division].
  double get frequencyHz => (bpm / 60.0) * division.cyclesPerQuarter;

  double get currentPhase => _phase;

  void reset([double initialPhase = 0.0]) {
    _phase = initialPhase - initialPhase.floorToDouble();
  }

  /// Advances the LFO by [dtSeconds] and returns bipolar modulation in `[-depth, +depth]`.
  double step(double dtSeconds) {
    if (!dtSeconds.isFinite || dtSeconds <= 0.0) {
      return evaluateAtPhase((_phase + phaseOffset) % 1.0) * depth;
    }
    final prevPhase = _phase;
    final nextPhase = _phase + (frequencyHz * dtSeconds);
    final wrapped = nextPhase - nextPhase.floorToDouble();
    if (nextPhase >= 1.0 || wrapped < prevPhase) {
      _heldRandom = _nextDeterministicBipolar();
    }
    _phase = wrapped;
    return evaluateAtPhase((_phase + phaseOffset) % 1.0) * depth;
  }

  /// Evaluates normalized waveform value in `[-1.0, +1.0]` at normalized phase `[0, 1)`.
  double evaluateAtPhase(double normalizedPhase) {
    final p = normalizedPhase - normalizedPhase.floorToDouble();
    return switch (waveform) {
      LfoWaveform.sine => math.sin(2.0 * math.pi * p),
      LfoWaveform.triangle => 1.0 - 4.0 * (p - 0.5).abs(),
      LfoWaveform.sawtooth => (2.0 * p) - 1.0,
      LfoWaveform.square => p < 0.5 ? 1.0 : -1.0,
      LfoWaveform.sampleAndHold => _heldRandom,
    };
  }

  double _nextDeterministicBipolar() {
    _rngState = ((_rngState * 1664525) + 1013904223) & 0x7FFFFFFF;
    return (_rngState / 0x3FFFFFFF) - 1.0;
  }
}
