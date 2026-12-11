import 'dart:io';
import 'dart:math' as m;
import 'dart:typed_data';

import 'package:tunner/core/music_domain/mcleod_pitch_method.dart';

void main() {
  const sr = 48000, n = 4096, hop = 512;
  const f = 27.5;
  final length = sr * 5, random = m.Random(42);
  final x = Float64List(length);
  double phase = 0;
  for (int i = 0; i < length; i++) {
    final hz = i < sr * 3 ? f : f * m.pow(2, 20 / 1200);
    phase += 2 * m.pi * hz / sr;
    x[i] =
        0.6 *
        (m.sin(phase) +
            0.0316227766 * m.sqrt(1.5) * (2 * random.nextDouble() - 1));
  }
  const detector = McleodPitchMethod();
  final scratch = McleodScratch();
  final alphas = [1.0, 0.2, 0.1, 0.05, 0.025, -0.025];
  final states = List<double>.filled(alphas.length, 0);
  final min = List<double>.filled(alphas.length, 999);
  final max = List<double>.filled(alphas.length, -999);
  final cross = List<int>.filled(alphas.length, -1);
  int count = 0;
  final watch = Stopwatch()..start();
  for (int end = n; end <= length; end += hop) {
    final r = detector.estimatePitch(
      Float64List.sublistView(x, end - n, end),
      sampleRate: sr,
      scratch: scratch,
    );
    if (!r.pitched) continue;
    final c = 1200 * m.log(r.pitchHz / f) / m.ln2;
    for (var k = 0; k < alphas.length; k++) {
      if (count == 0) {
        states[k] = c;
      } else {
        final a = alphas[k] < 0
            ? ((c - states[k]).abs() > 3 ? 1.0 : -alphas[k])
            : alphas[k];
        states[k] += a * (c - states[k]);
      }
      if (end >= sr && end < sr * 3) {
        min[k] = m.min(min[k], states[k]);
        max[k] = m.max(max[k], states[k]);
      }
      if (end >= sr * 3 && cross[k] < 0 && states[k] >= 18) cross[k] = end;
    }
    count++;
  }
  watch.stop();
  stdout.writeln(
    'frames=$count total_us=${watch.elapsedMicroseconds} us_per_frame=${watch.elapsedMicroseconds / count}',
  );
  for (var k = 0; k < alphas.length; k++) {
    stdout.writeln(
      'alpha=${alphas[k]} min=${min[k]} max=${max[k]} maxabs=${m.max(min[k].abs(), max[k].abs())} spread=${max[k] - min[k]} t90_ms=${(cross[k] - sr * 3) / sr * 1000}',
    );
  }
}
