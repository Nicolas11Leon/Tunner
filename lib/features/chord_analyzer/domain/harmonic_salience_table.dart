import 'dart:typed_data';

import '../../../core/domain/theory/theory.dart';

/// Reusable MIDI indices for the first five harmonics of each MIDI note.
class HarmonicSalienceTable {
  static const int harmonicCount = 5;
  final Float64List frequencies = Float64List(128);
  final Int16List _indices = Int16List(128 * harmonicCount);
  final Uint8List _audibleCounts = Uint8List(128);
  double? _reference;
  double? _sampleRate;

  void configure({required double a4Ref, required double sampleRate}) {
    if (_reference == a4Ref && _sampleRate == sampleRate) return;
    _reference = a4Ref;
    _sampleRate = sampleRate;
    for (var midi = 0; midi < 128; midi++) {
      final fundamental = PitchConverter.midiToFrequency(midi, a4: a4Ref);
      frequencies[midi] = fundamental;
      var audible = 0;
      for (var h = 1; h <= harmonicCount; h++) {
        final frequency = fundamental * h;
        if (frequency < sampleRate / 2) audible++;
        final index = PitchConverter.frequencyToContinuousMidi(
          frequency,
          a4: a4Ref,
        ).round();
        _indices[midi * harmonicCount + h - 1] = index <= 127 ? index : -1;
      }
      _audibleCounts[midi] = audible;
    }
  }

  int index(int midi, int harmonic) =>
      _indices[midi * harmonicCount + harmonic - 1];

  int audibleCount(int midi) => _audibleCounts[midi];
}
