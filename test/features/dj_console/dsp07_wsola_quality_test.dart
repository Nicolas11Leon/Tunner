import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

double _estimateDominantFrequencyHz(Float32List samples, int sampleRate) {
  if (samples.length < 64) return 0.0;
  final start = samples.length ~/ 6;
  final end = (samples.length * 5) ~/ 6;
  final crossings = <double>[];
  for (var i = start + 1; i < end; i++) {
    final prev = samples[i - 1];
    final curr = samples[i];
    if (prev <= 0.0 && curr > 0.0) {
      final denom = curr - prev;
      final frac = denom > 1e-12 ? -prev / denom : 0.0;
      crossings.add(i - 1 + frac);
    }
  }
  if (crossings.length < 2) return 0.0;
  final period = (crossings.last - crossings.first) / (crossings.length - 1);
  return period > 0.0 ? sampleRate / period : 0.0;
}

double _maxAdjacentDiff(Float32List samples, int start, int end) {
  var maxDiff = 0.0;
  final safeStart = math.max(1, start);
  final safeEnd = math.min(samples.length, end);
  for (var i = safeStart; i < safeEnd; i++) {
    maxDiff = math.max(maxDiff, (samples[i] - samples[i - 1]).abs());
  }
  return maxDiff;
}

double _rms(Float32List samples) {
  if (samples.isEmpty) return 0.0;
  var energy = 0.0;
  for (final sample in samples) {
    energy += sample * sample;
  }
  return math.sqrt(energy / samples.length);
}

void main() {
  group('DSP-07 native WSOLA quality', () {
    test(
      'Native WSOLA preserves stationary pitch across the supported tempo limits',
      () {
        const sampleRate = 48000;
        const inFrames = 48000;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: 256,
        );
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);

        final tone = Float32List.fromList(
          List<double>.generate(
            inFrames,
            (i) =>
                0.55 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate) +
                0.2 * math.sin(2.0 * math.pi * 880.0 * i / sampleRate),
          ),
        );

        for (final ratio in <double>[0.5, 0.85, 1.15, 2.0]) {
          final output = engine.wsolaStretchMono(
            tone,
            tempoRatio: ratio,
            sampleRate: sampleRate,
          );

          expect(output.length, closeTo((inFrames / ratio).round(), 1024));
          expect(
            _estimateDominantFrequencyHz(output, sampleRate),
            closeTo(440.0, 10.0),
          );
          expect(
            _maxAdjacentDiff(output, 512, output.length - 512),
            lessThan(0.2),
          );
          expect(output.every((sample) => sample.isFinite), isTrue);
        }
      },
    );

    test(
      'Native audio graph keeps distinct stereo tones finite with Key Lock enabled',
      () {
        const sampleRate = 48000;
        const inputFrames = 48000;
        const blockFrames = 256;
        final left = Float32List.fromList(
          List<double>.generate(
            inputFrames,
            (i) => 0.45 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate),
          ),
        );
        final right = Float32List.fromList(
          List<double>.generate(
            inputFrames,
            (i) => 0.25 * math.sin(2.0 * math.pi * 660.0 * i / sampleRate),
          ),
        );
        for (final ratio in <double>[0.5, 0.85, 1.15, 2.0]) {
          final engine = NativeAudioEngineFfi(
            sampleRate: sampleRate,
            blockSize: blockFrames,
          );
          addTearDown(engine.dispose);
          expect(engine.isNativeAvailable, isTrue);
          expect(engine.loadTrackBuffer(0, left, right: right), equals(0));
          expect(
            engine.setTrackTimePitch(0, keyLock: true, tempoRatio: ratio),
            equals(0),
          );

          final renderedLeft = <double>[];
          final renderedRight = <double>[];
          final outL = Float32List(blockFrames);
          final outR = Float32List(blockFrames);
          for (int block = 0; block < 64; block++) {
            expect(
              engine.renderBlock(leftOut: outL, rightOut: outR),
              equals(0),
            );
            renderedLeft.addAll(outL);
            renderedRight.addAll(outR);
          }
          final stereoL = Float32List.fromList(renderedLeft);
          final stereoR = Float32List.fromList(renderedRight);

          expect(stereoL.any((sample) => sample.abs() > 0.01), isTrue);
          expect(stereoR.any((sample) => sample.abs() > 0.01), isTrue);
          expect(stereoL.every((sample) => sample.isFinite), isTrue);
          expect(stereoR.every((sample) => sample.isFinite), isTrue);
          expect(
            _estimateDominantFrequencyHz(stereoL, sampleRate),
            closeTo(440.0, 10.0),
            reason: 'ratio=$ratio left',
          );
          expect(
            _estimateDominantFrequencyHz(stereoR, sampleRate),
            closeTo(660.0, 10.0),
            reason: 'ratio=$ratio right',
          );
          expect(
            _rms(stereoL) / _rms(stereoR),
            closeTo(0.45 / 0.25, 0.15),
            reason: 'ratio=$ratio stereo energy balance',
          );
        }
      },
    );

    test(
      'Native WSOLA retains onset energy at its nominal output time at tempo limits',
      () {
        const sampleRate = 48000;
        const inFrames = 48000;
        const transientFrames = <int>[6000, 12000, 18000, 24000];
        final input = Float32List.fromList(
          List<double>.generate(
            inFrames,
            (i) => 0.08 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate),
          ),
        );
        for (final position in transientFrames) {
          input[position] += 0.9;
        }

        final engine = NativeAudioEngineFfi(sampleRate: sampleRate);
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);
        for (final ratio in <double>[0.5, 0.85, 1.15, 2.0]) {
          final output = engine.wsolaStretchMono(
            input,
            tempoRatio: ratio,
            sampleRate: sampleRate,
          );
          for (final position in transientFrames) {
            final expected = (position / ratio).round();
            final start = math.max(0, expected - 256);
            final end = math.min(output.length, expected + 257);
            var localPeak = 0.0;
            for (var i = start; i < end; i++) {
              localPeak = math.max(localPeak, output[i].abs());
            }
            expect(
              localPeak,
              greaterThan(0.3),
              reason: 'ratio=$ratio input frame=$position',
            );
          }
        }
      },
    );
    test(
      'Native WSOLA changes tempo during playback without resetting pitch or state',
      () {
        const sampleRate = 48000;
        const blockFrames = 256;
        const blocksPerRatio = 64;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockFrames,
        );
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);

        final left = Float32List.fromList(
          List<double>.generate(
            sampleRate,
            (i) => 0.45 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate),
          ),
        );
        final right = Float32List.fromList(
          List<double>.generate(
            sampleRate,
            (i) => 0.25 * math.sin(2.0 * math.pi * 660.0 * i / sampleRate),
          ),
        );
        expect(engine.loadTrackBuffer(0, left, right: right, loop: true), 0);
        expect(engine.setTrackTimePitch(0, keyLock: true, tempoRatio: 0.85), 0);

        final outputL = <double>[];
        final outputR = <double>[];
        final blockL = Float32List(blockFrames);
        final blockR = Float32List(blockFrames);
        void renderRatio() {
          for (var block = 0; block < blocksPerRatio; block++) {
            expect(engine.renderBlock(leftOut: blockL, rightOut: blockR), 0);
            outputL.addAll(blockL);
            outputR.addAll(blockR);
          }
        }

        renderRatio();
        final transition = outputL.length;
        expect(engine.setTrackTimePitch(0, keyLock: true, tempoRatio: 1.15), 0);
        renderRatio();

        final firstLeft = Float32List.fromList(outputL.sublist(0, transition));
        final firstRight = Float32List.fromList(outputR.sublist(0, transition));
        final secondLeft = Float32List.fromList(outputL.sublist(transition));
        final secondRight = Float32List.fromList(outputR.sublist(transition));
        expect(
          _estimateDominantFrequencyHz(firstLeft, sampleRate),
          closeTo(440.0, 10.0),
        );
        expect(
          _estimateDominantFrequencyHz(firstRight, sampleRate),
          closeTo(660.0, 10.0),
        );
        expect(
          _estimateDominantFrequencyHz(secondLeft, sampleRate),
          closeTo(440.0, 10.0),
        );
        expect(
          _estimateDominantFrequencyHz(secondRight, sampleRate),
          closeTo(660.0, 10.0),
        );
        final combinedLeft = Float32List.fromList(outputL);
        expect(
          _maxAdjacentDiff(combinedLeft, transition - 8, transition + 8),
          lessThan(0.2),
        );
      },
    );

    test(
      'Native WSOLA handles partial source, EOF and silence without stale output',
      () {
        const sampleRate = 48000;
        const blockFrames = 256;
        final shortEngine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockFrames,
        );
        addTearDown(shortEngine.dispose);
        final shortInput = Float32List.fromList(
          List<double>.generate(
            4097,
            (i) => 0.2 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate),
          ),
        );
        expect(shortEngine.loadTrackBuffer(0, shortInput), 0);
        expect(
          shortEngine.setTrackTimePitch(0, keyLock: true, tempoRatio: 1.15),
          0,
        );
        final shortOutputL = <double>[];
        final shortOutputR = <double>[];
        final shortBlockL = Float32List(blockFrames);
        final shortBlockR = Float32List(blockFrames);
        for (var block = 0; block < 32; block++) {
          expect(
            shortEngine.renderBlock(
              leftOut: shortBlockL,
              rightOut: shortBlockR,
            ),
            0,
          );
          shortOutputL.addAll(shortBlockL);
          shortOutputR.addAll(shortBlockR);
        }
        expect(shortOutputL.every((sample) => sample.isFinite), isTrue);
        expect(shortOutputR.every((sample) => sample.isFinite), isTrue);
        expect(shortOutputL.any((sample) => sample.abs() > 0.01), isTrue);
        final tailL = shortOutputL.sublist(shortOutputL.length - 1024);
        final tailR = shortOutputR.sublist(shortOutputR.length - 1024);
        expect(tailL.every((sample) => sample.abs() < 1e-4), isTrue);
        expect(tailR.every((sample) => sample.abs() < 1e-4), isTrue);

        final silenceEngine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: blockFrames,
        );
        addTearDown(silenceEngine.dispose);
        expect(
          silenceEngine.loadTrackBuffer(0, Float32List(4096), loop: true),
          0,
        );
        expect(
          silenceEngine.setTrackTimePitch(0, keyLock: true, tempoRatio: 0.85),
          0,
        );
        final silenceL = Float32List(blockFrames);
        final silenceR = Float32List(blockFrames);
        for (var block = 0; block < 16; block++) {
          expect(
            silenceEngine.renderBlock(leftOut: silenceL, rightOut: silenceR),
            0,
          );
          expect(silenceL.every((sample) => sample == 0.0), isTrue);
          expect(silenceR.every((sample) => sample == 0.0), isTrue);
        }
      },
    );
  });
}
