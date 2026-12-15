import 'dart:io';
import 'package:tunner/core/domain/theory/theory.dart';
import 'package:tunner/features/chord_analyzer/domain/harmonic_salience_table.dart';

void main() {
  const frames = 2000;
  const reference = 440.0;
  const rate = 44100.0;
  final table = HarmonicSalienceTable()
    ..configure(a4Ref: reference, sampleRate: rate);
  int direct() {
    var sum = 0;
    for (var frame = 0; frame < frames; frame++) {
      for (var midi = 40; midi <= 84; midi++) {
        final f = PitchConverter.midiToFrequency(midi, a4: reference);
        for (var h = 1; h <= HarmonicSalienceTable.harmonicCount; h++) {
          if (f * h >= rate / 2) break;
          sum += PitchConverter.frequencyToContinuousMidi(
            f * h,
            a4: reference,
          ).round();
        }
      }
    }
    return sum;
  }

  int cached() {
    var sum = 0;
    for (var frame = 0; frame < frames; frame++) {
      for (var midi = 40; midi <= 84; midi++) {
        for (var h = 1; h <= table.audibleCount(midi); h++) {
          final index = table.index(midi, h);
          if (index >= 0) sum += index;
        }
      }
    }
    return sum;
  }

  direct();
  cached();
  final watch = Stopwatch()..start();
  final expected = direct();
  final directUs = watch.elapsedMicroseconds;
  watch
    ..reset()
    ..start();
  final actual = cached();
  final cachedUs = watch.elapsedMicroseconds;
  if (expected != actual) throw StateError('Index mismatch');
  stdout.writeln('direct_us=$directUs cached_us=$cachedUs checksum=$actual');
}
