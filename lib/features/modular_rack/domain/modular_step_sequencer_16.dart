/// Single step in the 16-step modular rack sequencer.
class SequencerStep {
  final bool enabled;
  final int midiNote;
  final double gate; // (0.05..1.0)
  final double velocity; // (0.0..1.0)
  final double probability; // (0.0..1.0)

  const SequencerStep({
    this.enabled = true,
    this.midiNote = 60,
    this.gate = 0.8,
    this.velocity = 0.85,
    this.probability = 1.0,
  });

  SequencerStep copyWith({
    bool? enabled,
    int? midiNote,
    double? gate,
    double? velocity,
    double? probability,
  }) {
    return SequencerStep(
      enabled: enabled ?? this.enabled,
      midiNote: (midiNote ?? this.midiNote).clamp(0, 127),
      gate: (gate ?? this.gate).clamp(0.05, 1.0),
      velocity: (velocity ?? this.velocity).clamp(0.0, 1.0),
      probability: (probability ?? this.probability).clamp(0.0, 1.0),
    );
  }
}

/// Deterministic 16-step modular sequencer with per-step pitch, gate, velocity,
/// and trigger probability.
class ModularStepSequencer16 {
  static const int stepCount = 16;

  final List<SequencerStep> steps;
  int _cursor = 0;
  int _rngState = 0xCAFEBABE;

  ModularStepSequencer16({List<SequencerStep>? initialSteps})
    : steps = List<SequencerStep>.generate(
        stepCount,
        (i) => (initialSteps != null && i < initialSteps.length)
            ? initialSteps[i]
            : const SequencerStep(),
      );

  int get currentStepIndex => _cursor;

  void setStep(int index, SequencerStep step) {
    if (index < 0 || index >= stepCount) return;
    steps[index] = step;
  }

  void reset() => _cursor = 0;

  /// Advances one step and returns the triggered [SequencerStep] if enabled
  /// and probability passes, or `null` if muted/skipped.
  SequencerStep? advanceStep() {
    final step = steps[_cursor];
    _cursor = (_cursor + 1) % stepCount;
    if (!step.enabled || step.probability <= 0.0) return null;
    if (step.probability < 1.0) {
      _rngState = ((_rngState * 1664525) + 1013904223) & 0x7FFFFFFF;
      final roll = _rngState / 0x7FFFFFFF;
      if (roll > step.probability) return null;
    }
    return step;
  }
}
