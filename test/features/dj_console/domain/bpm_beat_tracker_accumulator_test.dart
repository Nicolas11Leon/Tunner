import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/dj_console/domain/bpm_beat_tracker_engine.dart';

void main() {
  test('incremental BPM matches batch reference across irregular chunks', () {
    const sampleRate = 44100;
    const targetBpm = 128.0;
    final samples = Float32List(sampleRate * 12);
    final beatInterval = (sampleRate * 60 / targetBpm).round();
    for (var beat = 0; beat < samples.length; beat += beatInterval) {
      for (var i = 0; i < 120 && beat + i < samples.length; i++) {
        samples[beat + i] = 1.0 - i / 120;
      }
    }

    final accumulator = BpmBeatTrackerAccumulator(sampleRate: sampleRate);
    var offset = 0;
    const chunkSizes = [1, 511, 129, 4093, 2048, 777];
    var chunkIndex = 0;
    while (offset < samples.length) {
      final end = (offset + chunkSizes[chunkIndex++ % chunkSizes.length]).clamp(
        0,
        samples.length,
      );
      accumulator.addSamples(Float32List.sublistView(samples, offset, end));
      offset = end;
    }

    final batch = BpmBeatTrackerEngine.estimateBpmOrNull(
      samples: samples,
      sampleRate: sampleRate,
    );
    final incremental = accumulator.estimateOrNull();
    expect(incremental, isNotNull);
    expect(incremental, closeTo(batch!, 1.0));
  });

  test('analysis state remains fixed as more PCM chunks are processed', () {
    final accumulator = BpmBeatTrackerAccumulator();
    final windowCapacity = accumulator.retainedWindowSamples;
    final onsetCapacity = accumulator.retainedOnsetSamples;
    final lagCount = accumulator.correlationLagCount;
    final chunk = Float32List(44100);
    for (var i = 0; i < 20; i++) {
      accumulator.addSamples(chunk);
    }

    expect(accumulator.processedSamples, 44100 * 20);
    expect(accumulator.retainedWindowSamples, windowCapacity);
    expect(accumulator.retainedOnsetSamples, onsetCapacity);
    expect(accumulator.correlationLagCount, lagCount);
  });
}
