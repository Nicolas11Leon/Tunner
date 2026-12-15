import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/chord_analyzer/data/polyphonic_analysis_isolate.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_analysis_worker.dart';
import 'package:tunner/features/chord_analyzer/domain/polyphonic_multitone_detector.dart';

void main() {
  const rate = 44100.0;
  List<double> tone(double frequency) => List<double>.generate(
    8192,
    (i) => 0.3 * math.sin(2 * math.pi * frequency * i / rate),
  );

  test(
    'persistent worker returns the same result as the inline detector',
    () async {
      final worker = IsolatePolyphonicAnalysisWorker();
      final inline = InlinePolyphonicAnalysisWorker(
        PolyphonicMultiToneDetector(),
      );
      try {
        final samples = tone(440);
        final expected = await inline.analyzeFile(
          samples: samples,
          sampleRate: rate,
          a4Ref: 440,
        );
        final result = Completer<void>();
        worker.submit(
          samples: samples,
          sampleRate: rate,
          a4Ref: 440,
          onResult: (actual, rms) {
            expect(
              actual.voices.map((v) => v.midiNumber),
              expected.result.voices.map((v) => v.midiNumber),
            );
            expect(rms, closeTo(expected.rms, 1e-9));
            result.complete();
          },
        );
        await result.future.timeout(const Duration(seconds: 15));
        final second = Completer<void>();
        worker.submit(
          samples: tone(523.25),
          sampleRate: rate,
          a4Ref: 440,
          onResult: (actual, _) {
            expect(actual.voices.map((v) => v.midiNumber), contains(72));
            second.complete();
          },
        );
        await second.future.timeout(const Duration(seconds: 15));
      } finally {
        worker.dispose();
        inline.dispose();
      }
    },
  );

  test('file analysis completes independently of the live queue', () async {
    final worker = IsolatePolyphonicAnalysisWorker();
    try {
      final result = await worker
          .analyzeFile(samples: tone(440), sampleRate: rate, a4Ref: 440)
          .timeout(const Duration(seconds: 15));
      expect(result.result.voices.map((v) => v.midiNumber), contains(69));
      expect(result.rms, greaterThan(0));
    } finally {
      worker.dispose();
    }
  });
}
