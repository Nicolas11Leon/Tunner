import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/reverb/ir_convolution_processor.dart';
import 'package:tunner/core/audio/domain/reverb/schroeder_reverb_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';
import 'package:tunner/features/dj_console/data/dj_deck_audio_service.dart';
import 'package:tunner/features/dj_console/data/memory_dj_deck_audio_player.dart';
import 'package:tunner/features/dj_console/domain/dj_audio_processor.dart';
import 'package:tunner/features/dj_console/domain/dj_deck_entity.dart';
import 'package:tunner/features/dj_console/domain/dj_fader_law.dart';
import 'package:tunner/features/dj_console/presentation/dj_console_view_model.dart';
import 'package:tunner/features/dj_console/presentation/dj_vertical_channel_strip.dart';

double _estimateDominantFrequencyHz(Float32List samples, int sampleRate) {
  if (samples.length < 64) return 0.0;
  // Estimate frequency via positive-going zero crossings over steady middle region
  final int start = samples.length ~/ 6;
  final int end = (samples.length * 5) ~/ 6;
  final List<double> crossings = <double>[];
  for (int i = start + 1; i < end; i++) {
    final double prev = samples[i - 1];
    final double curr = samples[i];
    if (prev <= 0.0 && curr > 0.0) {
      final double denom = curr - prev;
      final double frac = denom > 1e-12 ? (-prev / denom) : 0.0;
      crossings.add((i - 1) + frac);
    }
  }
  if (crossings.length < 2) return 0.0;
  final double avgPeriodSamples =
      (crossings.last - crossings.first) / (crossings.length - 1);
  if (avgPeriodSamples <= 0.0) return 0.0;
  return sampleRate / avgPeriodSamples;
}

double _maxAdjacentDiff(Float32List samples, int start, int end) {
  double maxDiff = 0.0;
  final int safeStart = math.max(1, start);
  final int safeEnd = math.min(samples.length, end);
  for (int i = safeStart; i < safeEnd; i++) {
    final double d = (samples[i] - samples[i - 1]).abs();
    if (d > maxDiff) maxDiff = d;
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

Float32List _directConvolveReference(Float32List x, Float32List h) {
  final out = Float32List(x.length + h.length - 1);
  for (int i = 0; i < x.length; i++) {
    final xi = x[i];
    for (int k = 0; k < h.length; k++) {
      out[i + k] += xi * h[k];
    }
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A2-US-4.8 Biquad / EQ / FX Persistent State per Deck', () {
    test(
      'DjAudioProcessor maintains exact biquad phase continuity across consecutive blocks per deck',
      () {
        const sampleRate = 48000;
        const totalFrames = 1024;
        const split = 512;

        final fullSine = Float32List(totalFrames);
        for (int i = 0; i < totalFrames; i++) {
          fullSine[i] =
              0.6 * math.sin(2.0 * math.pi * 440.0 * (i / sampleRate)) +
              0.3 * math.sin(2.0 * math.pi * 3200.0 * (i / sampleRate));
        }

        // Single contiguous processing
        final refProcessor = DjAudioProcessor(sampleRate: sampleRate);
        final refEq = refProcessor.apply3BandEqForDeck(
          'A',
          fullSine,
          eqLow: 1.3,
          eqMid: 0.7,
          eqHigh: 0.4,
        );

        // Two consecutive blocks processed with persistent state on Deck A
        final blockProcessor = DjAudioProcessor(sampleRate: sampleRate);
        final b1 = Float32List.sublistView(fullSine, 0, split);
        final b2 = Float32List.sublistView(fullSine, split, totalFrames);

        final out1 = blockProcessor.apply3BandEqForDeck(
          'A',
          b1,
          eqLow: 1.3,
          eqMid: 0.7,
          eqHigh: 0.4,
        );
        // Process Deck B independently in between to ensure Deck A state is isolated
        blockProcessor.apply3BandEqForDeck(
          'B',
          b1,
          eqLow: 0.1,
          eqMid: 1.5,
          eqHigh: 0.2,
        );
        final out2 = blockProcessor.apply3BandEqForDeck(
          'A',
          b2,
          eqLow: 1.3,
          eqMid: 0.7,
          eqHigh: 0.4,
        );

        for (int i = 0; i < split; i++) {
          expect(out1[i], closeTo(refEq[i], 1e-5));
          expect(out2[i], closeTo(refEq[split + i], 1e-5));
        }

        // Verify boundary between out1.last and out2.first has no step click
        final boundaryJump = (out2[0] - out1[split - 1]).abs();
        final refJump = (refEq[split] - refEq[split - 1]).abs();
        expect(boundaryJump, closeTo(refJump, 1e-5));
      },
    );

    test(
      'NativeAudioEngineFfi persists biquad EQ and bipolar filter state across blocks',
      () {
        const sampleRate = 48000;
        final engineContiguous = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: 512,
        );
        final engineChunked = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: 256,
        );
        addTearDown(engineContiguous.dispose);
        addTearDown(engineChunked.dispose);

        expect(engineContiguous.isNativeAvailable, isTrue);
        expect(engineChunked.isNativeAvailable, isTrue);

        for (final eng in [engineContiguous, engineChunked]) {
          expect(eng.setMasterLimiter(enabled: false), equals(0));
          expect(eng.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
          expect(eng.setBusPan(0, -1.0, rampMs: 0.0), equals(0));
          expect(
            eng.setTrackEqBand(0, 0, gainLinear: 1.4, rampMs: 0.0),
            equals(0),
          );
          expect(
            eng.setTrackEqBand(0, 1, gainLinear: 0.6, rampMs: 0.0),
            equals(0),
          );
          expect(
            eng.setTrackEqBand(0, 2, gainLinear: 0.2, rampMs: 0.0),
            equals(0),
          );
          expect(eng.setTrackFilter(0, -0.5, rampMs: 0.0), equals(0));
        }

        final input = Float32List.fromList(
          List<double>.generate(
            512,
            (i) => 0.7 * math.sin(2.0 * math.pi * 600.0 * (i / sampleRate)),
          ),
        );

        expect(engineContiguous.writeTrackPcm(0, input, input), equals(512));
        final refL = Float32List(512);
        final refR = Float32List(512);
        expect(
          engineContiguous.renderBlock(leftOut: refL, rightOut: refR),
          equals(0),
        );

        final chunk1 = Float32List.sublistView(input, 0, 256);
        final chunk2 = Float32List.sublistView(input, 256, 512);
        final out1L = Float32List(256);
        final out1R = Float32List(256);
        final out2L = Float32List(256);
        final out2R = Float32List(256);

        expect(engineChunked.writeTrackPcm(0, chunk1, chunk1), equals(256));
        expect(
          engineChunked.renderBlock(leftOut: out1L, rightOut: out1R),
          equals(0),
        );
        expect(engineChunked.writeTrackPcm(0, chunk2, chunk2), equals(256));
        expect(
          engineChunked.renderBlock(leftOut: out2L, rightOut: out2R),
          equals(0),
        );

        for (int i = 0; i < 256; i++) {
          expect(out1L[i], closeTo(refL[i], 1e-4));
          expect(out2L[i], closeTo(refL[256 + i], 1e-4));
        }
      },
    );
  });

  group('A2-US-4.8 Bandlimited Sinc Resampling & WSOLA Time-Stretch', () {
    test(
      'Native bandlimited sinc resampler suppresses above-Nyquist aliasing on upspeed',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);

        // Input tone at 18 kHz (0.375 * fs). At rate 2.0, new Nyquist relative to
        // original is 12 kHz (fs/4), so 18 kHz would alias to 6 kHz without bandlimiting.
        const n = 2048;
        final highTone = Float32List.fromList(
          List<double>.generate(
            n,
            (i) => math.sin(2.0 * math.pi * 18000.0 * (i / 48000.0)),
          ),
        );

        final out = engine.sincResampleMono(highTone, rateRatio: 2.0);
        expect(out.length, greaterThan(400));

        // After settling past kernel half-width, RMS of aliased signal must be heavily attenuated
        double sumSq = 0.0;
        int count = 0;
        for (int i = 64; i < out.length - 64; i++) {
          sumSq += out[i] * out[i];
          count++;
        }
        final rms = math.sqrt(sumSq / count);
        expect(rms, lessThan(0.08));
      },
    );

    test(
      'Native WSOLA time-stretcher changes tempo while preserving pitch and frame continuity',
      () {
        const sampleRate = 48000;
        final engine = NativeAudioEngineFfi(
          sampleRate: sampleRate,
          blockSize: 256,
        );
        addTearDown(engine.dispose);
        expect(engine.isNativeAvailable, isTrue);

        // 0.5 s pure 440 Hz tone
        const inFrames = 24000;
        final tone = Float32List.fromList(
          List<double>.generate(
            inFrames,
            (i) => 0.8 * math.sin(2.0 * math.pi * 440.0 * (i / sampleRate)),
          ),
        );

        // Speed up tempo by 1.25x (+25%): output should be ~19200 frames, pitch stays ~440 Hz
        final faster = engine.wsolaStretchMono(
          tone,
          tempoRatio: 1.25,
          sampleRate: sampleRate,
        );
        expect(faster.length, closeTo((inFrames / 1.25).round(), 1024));
        final fasterFreq = _estimateDominantFrequencyHz(faster, sampleRate);
        expect(fasterFreq, closeTo(440.0, 10.0));

        // Verify zero large discontinuity/cut across WSOLA frames
        final maxStepFaster = _maxAdjacentDiff(
          faster,
          512,
          faster.length - 512,
        );
        // Theoretical max sample step of 440 Hz @ 48 kHz with amp 0.8 is 0.8 * 2*pi*440/48000 ~= 0.046
        expect(maxStepFaster, lessThan(0.15));

        // Slow down tempo by 0.80x (-20%): output should be ~30000 frames, pitch stays ~440 Hz
        final slower = engine.wsolaStretchMono(
          tone,
          tempoRatio: 0.80,
          sampleRate: sampleRate,
        );
        expect(slower.length, closeTo((inFrames / 0.80).round(), 1024));
        final slowerFreq = _estimateDominantFrequencyHz(slower, sampleRate);
        expect(slowerFreq, closeTo(440.0, 10.0));
        final maxStepSlower = _maxAdjacentDiff(
          slower,
          512,
          slower.length - 512,
        );
        expect(maxStepSlower, lessThan(0.15));
      },
    );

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

  group('A2-US-4.8 Default loop: false on DJ Decks', () {
    test(
      'DjDeckEntity, DjDeckAudioService, MemoryDjDeckAudioPlayer and native graph default to loop: false',
      () async {
        const entity = DjDeckEntity(deckId: 'A');
        expect(entity.isLoopActive, isFalse);

        final memPlayer = MemoryDjDeckAudioPlayer();
        expect(memPlayer.isLoopingA, isFalse);
        expect(memPlayer.isLoopingB, isFalse);
        await memPlayer.loadDeckTrack('A', title: 'Track A');
        expect(memPlayer.isLoopingA, isFalse);

        final service = DjDeckAudioService(
          audioEngine: MemoryStudioAudioEngine(),
        );
        addTearDown(service.dispose);
        await service.loadDeckTrack('A', title: 'Track A', bpm: 124.0);
        await service.loadDeckTrack('B', title: 'Track B', bpm: 128.0);
        expect(service.isDeckLooping('A'), isFalse);
        expect(service.isDeckLooping('B'), isFalse);

        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
        addTearDown(engine.dispose);
        expect(engine.setMasterLimiter(enabled: false), equals(0));
        expect(engine.getTrackLoop(0), isFalse);
        expect(engine.getTrackLoop(1), isFalse);

        // Finite buffer written to track 0 should not repeat once consumed
        final pulse = Float32List.fromList(List<double>.filled(128, 0.5));
        expect(engine.writeTrackPcm(0, pulse, pulse), equals(128));
        final outL = Float32List(128);
        final outR = Float32List(128);
        expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        expect(outL.any((s) => s.abs() > 0.1), isTrue);

        // Next block has no more samples -> emits exact silence because loop is false
        expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
        expect(outL.every((s) => s.abs() < 1e-6), isTrue);
      },
    );
  });

  group('A2-US-4.8 Freeverb 8 Combs + 4 All-Pass & FFT Partitioned Convolution', () {
    test(
      'SchroederReverbEngine and Native Freeverb implement 8 parallel combs + 4 series all-pass',
      () {
        final reverb = SchroederReverbEngine(
          sampleRate: 48000,
          roomSize: 0.75,
          damping: 0.35,
          wetMix: 0.5,
          dryMix: 0.5,
        );
        expect(reverb.combCount, equals(8));
        expect(reverb.allPassCount, equals(4));

        final inL = Float32List(2048);
        final inR = Float32List(2048);
        final outL = Float32List(2048);
        final outR = Float32List(2048);
        inL[0] = 1.0;
        inR[0] = 1.0;

        reverb.processStereo(inL, inR, outL, outR, 2048);
        expect(outL.sublist(100).any((s) => s.abs() > 1e-4), isTrue);

        // Native engine Freeverb verification
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
        addTearDown(engine.dispose);
        expect(engine.freeverbCombCount, equals(8));
        expect(engine.freeverbAllPassCount, equals(4));
        expect(engine.setMasterLimiter(enabled: false), equals(0));
        expect(engine.setTrackRouteBus(0, 0), equals(0));
        expect(
          engine.setBusReverb(0, active: true, roomSize: 0.8, damping: 0.3),
          equals(0),
        );
        expect(
          engine.setBusReverbMix(0, wet: 0.8, width: 1.0, bypassed: false),
          equals(0),
        );

        final impulse = Float32List(256);
        impulse[0] = 1.0;
        expect(engine.writeTrackPcm(0, impulse, impulse), equals(256));
        final revL = Float32List(256);
        final revR = Float32List(256);
        expect(engine.renderBlock(leftOut: revL, rightOut: revR), equals(0));

        // Render subsequent silent blocks and verify dense reverb tail emerges
        double tailEnergy = 0.0;
        for (int b = 0; b < 12; b++) {
          expect(engine.renderBlock(leftOut: revL, rightOut: revR), equals(0));
          for (final s in revL) {
            tailEnergy += s * s;
          }
        }
        expect(tailEnergy, greaterThan(1e-4));
      },
    );

    test(
      'IrConvolutionProcessor and Native FFT Convolver match linear convolution in O(N log M)',
      () {
        const processor = IrConvolutionProcessor();
        final rng = math.Random(123);
        final signal = Float32List.fromList(
          List<double>.generate(
            600,
            (i) => (rng.nextDouble() * 2.0 - 1.0) * 0.5,
          ),
        );
        final ir = Float32List.fromList(
          List<double>.generate(
            300,
            (i) => math.exp(-i / 60.0) * (rng.nextDouble() * 2.0 - 1.0) * 0.3,
          ),
        );

        final expected = _directConvolveReference(signal, ir);
        final actual = processor.convolve(signal, ir, normalize: false);

        expect(actual.length, equals(expected.length));
        for (int i = 0; i < expected.length; i++) {
          expect(actual[i], closeTo(expected[i], 1e-4));
        }

        // Native FFT convolver verification
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 256);
        addTearDown(engine.dispose);
        final nativeOut = engine.fftConvolveMono(signal, ir);
        expect(nativeOut.length, greaterThanOrEqualTo(expected.length));
        for (int i = 0; i < expected.length; i++) {
          expect(nativeOut[i], closeTo(expected[i], 1e-4));
        }

        // Complexity check: O(N log M) FFT partitioned convolution is markedly faster than O(N*M) direct for large IR
        final longSignal = Float32List.fromList(
          List<double>.generate(
            8192,
            (i) => math.sin(2.0 * math.pi * 220.0 * i / 48000.0),
          ),
        );
        final longIr = IrConvolutionProcessor.generateSyntheticIr(
          rt60Seconds: 0.25,
          sampleRate: 48000.0,
        ); // M = 12000

        final swFft = Stopwatch()..start();
        final fftResult = processor.convolve(
          longSignal,
          longIr,
          normalize: false,
        );
        swFft.stop();

        final swDirect = Stopwatch()..start();
        final directResult = _directConvolveReference(longSignal, longIr);
        swDirect.stop();

        expect(fftResult.length, equals(directResult.length));
        expect(fftResult[4096], closeTo(directResult[4096], 1e-3));
        expect(
          swFft.elapsedMicroseconds,
          lessThan(swDirect.elapsedMicroseconds),
        );
      },
    );
  });

  group('A2-US-4.8 Smooth Bypass Crossfade & dB Fader Law', () {
    test('Bypass toggle crossfades smoothly without sample-level step clicks', () {
      const sampleRate = 48000;
      final engine = NativeAudioEngineFfi(
        sampleRate: sampleRate,
        blockSize: 512,
      );
      addTearDown(engine.dispose);
      expect(engine.setMasterLimiter(enabled: false), equals(0));
      expect(engine.setTrackPan(0, -1.0, rampMs: 0.0), equals(0));
      expect(engine.setBusPan(0, -1.0, rampMs: 0.0), equals(0));

      // Engage heavy low-pass filter on 2 kHz tone so wet << dry
      expect(
        engine.setTrackFilter(0, -0.9, bypassed: false, rampMs: 0.0),
        equals(0),
      );

      final tone = Float32List.fromList(
        List<double>.generate(
          512,
          (i) => 0.8 * math.sin(2.0 * math.pi * 2000.0 * (i / sampleRate)),
        ),
      );
      final outL = Float32List(512);
      final outR = Float32List(512);

      expect(engine.writeTrackPcm(0, tone, tone), equals(512));
      expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));
      final filteredLastSample = outL[511];
      expect(filteredLastSample.abs(), lessThan(0.25));

      // Toggle bypass ON with 5 ms smooth crossfade -> no step click at index 0
      expect(
        engine.setTrackFilter(0, -0.9, bypassed: true, rampMs: 5.0),
        equals(0),
      );
      expect(engine.writeTrackPcm(0, tone, tone), equals(512));
      expect(engine.renderBlock(leftOut: outL, rightOut: outR), equals(0));

      // First sample after bypass toggle should still be close to filtered trajectory (no jump to dry 0.8)
      final firstJump = (outL[0] - filteredLastSample).abs();
      expect(firstJump, lessThan(0.25));
      // After 5 ms (240 samples), signal reaches full dry amplitude
      expect(
        outL.sublist(260).reduce((a, b) => math.max(a.abs(), b.abs())),
        greaterThan(0.7),
      );

      // Dart SchroederReverbEngine smooth bypass crossfade check
      final reverb = SchroederReverbEngine(
        sampleRate: sampleRate,
        wetMix: 1.0,
        dryMix: 0.0,
      );
      final constDc = Float32List.fromList(List<double>.filled(512, 0.5));
      final revOutL = Float32List(512);
      final revOutR = Float32List(512);
      reverb.processStereo(constDc, constDc, revOutL, revOutR, 512);
      final prevVal = revOutL[511];
      reverb.setBypassed(true, rampMs: 5.0);
      reverb.processStereo(constDc, constDc, revOutL, revOutR, 512);
      expect((revOutL[0] - prevVal).abs(), lessThan(0.05));
      expect(revOutL[511], closeTo(0.5, 1e-4));
    });

    test(
      'DjFaderLaw converts fader position to dB with -96 dB floor and connects through ViewModel',
      () {
        expect(DjFaderLaw.faderPositionToDb(1.0), closeTo(0.0, 1e-6));
        expect(DjFaderLaw.faderPositionToDb(0.0), equals(-96.0));
        expect(DjFaderLaw.faderPositionToLinear(0.0), equals(0.0));
        expect(DjFaderLaw.faderPositionToLinear(1.0), closeTo(1.0, 1e-6));
        expect(
          DjFaderLaw.faderPositionToDb(0.70710678),
          closeTo(-6.0206, 0.05),
        );
        expect(
          DjFaderLaw.faderPositionToLinear(0.70710678),
          closeTo(0.5, 0.01),
        );

        final memPlayer = MemoryDjDeckAudioPlayer();
        final vm = DjConsoleViewModel(deckAudioPlayer: memPlayer);
        addTearDown(vm.dispose);

        vm.setCrossfaderPosition(
          -1.0,
        ); // Isolate Deck A without center -3 dB pan
        vm.setDeckVolume('A', 0.5);
        expect(vm.deckA.volumeDb, closeTo(-12.04, 0.1));
        expect(memPlayer.gainDbA, closeTo(-12.04, 0.1));

        vm.setEqGains('A', low: 1.2, mid: 0.8, high: 0.5);
        expect(memPlayer.eqLowA, closeTo(1.2, 1e-5));
        expect(memPlayer.eqMidA, closeTo(0.8, 1e-5));
        expect(memPlayer.eqHighA, closeTo(0.5, 1e-5));

        vm.setChannelFilter('A', -0.6);
        expect(memPlayer.filterA, closeTo(-0.6, 1e-5));

        vm.setDeckReverbSend('A', 0.45);
        expect(memPlayer.reverbSendA, closeTo(0.45, 1e-5));

        vm.toggleKeyLock('A');
        expect(memPlayer.keyLockA, equals(vm.deckA.isKeyLockEnabled));
      },
    );

    testWidgets(
      'DjVerticalChannelStrip displays dB fader readout without Solo grabacion placeholder',
      (tester) async {
        final vm = DjConsoleViewModel();
        addTearDown(vm.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 700,
                child: DjVerticalChannelStrip(
                  deckId: 'A',
                  deck: vm.deckA,
                  viewModel: vm,
                  accentColor: const Color(0xFF00E5FF),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Solo grabacion'), findsNothing);
        expect(find.textContaining('SOLO GRABACION'), findsNothing);
        expect(find.text('HIGH'), findsOneWidget);
        expect(find.text('MID'), findsOneWidget);
        expect(find.text('LOW'), findsOneWidget);
        expect(find.text('FILTER'), findsOneWidget);
        expect(find.textContaining('dB'), findsWidgets);
      },
    );
  });
}
