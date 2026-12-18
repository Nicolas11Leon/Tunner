/// Arpeggiator playback order patterns.
enum ArpeggiatorPattern { up, down, upDown, random }

/// Pure polyphonic arpeggiator synchronized to the master step clock, supporting
/// Up, Down, Up-Down, and deterministic Random patterns across 1..4 octaves.
class PolyphonicArpeggiator {
  ArpeggiatorPattern pattern;
  int octaves; // 1..4
  int _stepIndex = 0;
  int _rngState = 0x1234ABCD;
  final Set<int> _heldMidiNotes = <int>{};

  PolyphonicArpeggiator({this.pattern = ArpeggiatorPattern.up, int octaves = 1})
    : octaves = octaves.clamp(1, 4);

  void noteOn(int midiNote) => _heldMidiNotes.add(midiNote.clamp(0, 127));
  void noteOff(int midiNote) => _heldMidiNotes.remove(midiNote.clamp(0, 127));
  void clear() {
    _heldMidiNotes.clear();
    _stepIndex = 0;
  }

  /// Builds the ordered expanded pitch sequence across [octaves].
  List<int> buildSequence() {
    if (_heldMidiNotes.isEmpty) return const [];
    final base = _heldMidiNotes.toList()..sort();
    final expanded = <int>[];
    for (int oct = 0; oct < octaves; oct++) {
      for (final n in base) {
        final shifted = n + (oct * 12);
        if (shifted <= 127) expanded.add(shifted);
      }
    }
    if (expanded.isEmpty) return const [];

    switch (pattern) {
      case ArpeggiatorPattern.up:
      case ArpeggiatorPattern.random:
        return expanded;
      case ArpeggiatorPattern.down:
        return expanded.reversed.toList(growable: false);
      case ArpeggiatorPattern.upDown:
        if (expanded.length <= 1) return expanded;
        final back = expanded.reversed.skip(1).take(expanded.length - 2);
        return [...expanded, ...back];
    }
  }

  /// Advances one clock step and returns the next MIDI note, or `null` if no keys held.
  int? nextStep() {
    final seq = buildSequence();
    if (seq.isEmpty) return null;
    if (pattern == ArpeggiatorPattern.random) {
      _rngState = ((_rngState * 1664525) + 1013904223) & 0x7FFFFFFF;
      return seq[_rngState % seq.length];
    }
    final note = seq[_stepIndex % seq.length];
    _stepIndex = (_stepIndex + 1) % seq.length;
    return note;
  }
}
