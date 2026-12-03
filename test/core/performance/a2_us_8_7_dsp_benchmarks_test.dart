import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/vocal_autotune/domain/td_psola_pitch_shifter.dart';
import 'package:tunner/features/universal_importer/domain/vector_omr_engine.dart';
import 'package:tunner/core/audio/domain/reverb/schroeder_reverb_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_dsp_chain.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';

void main() {
  group('A2-US-8.7 DSP and Engine Benchmarks (DOC-07)', () {
    test('1. TdPsolaPitchShifter Benchmark', () {
      const shifter = TdPsolaPitchShifter();
      final inputSamples = Float64List(4410); // 100ms of audio at 44100Hz
      for (int i = 0; i < inputSamples.length; i++) {
        inputSamples[i] = (i % 100 < 50) ? 0.5 : -0.5;
      }

      final stopwatch = Stopwatch()..start();
      const iterations = 50;
      for (int i = 0; i < iterations; i++) {
        shifter.shiftPitch(
          inputSamples: inputSamples,
          pitchShiftRatio: 1.122, // ~2 semitones up
          detectedPitchHz: 440.0,
          sampleRate: 44100,
          preserveFormants: true,
        );
      }
      stopwatch.stop();

      final elapsedMs = stopwatch.elapsedMilliseconds;
      final avgPerIterUs = (stopwatch.elapsedMicroseconds / iterations);
      // ignore: avoid_print
      print(
        '[BENCHMARK] TdPsolaPitchShifter: $iterations iterations took ${elapsedMs}ms, avg: ${avgPerIterUs.toStringAsFixed(2)}us per 100ms buffer',
      );
      expect(avgPerIterUs, lessThan(50000.0));
    });

    test('2. VectorOmrEngine Benchmark', () {
      const engine = VectorOmrEngine();
      final lines = [
        const OmrLine(x1: 50, y1: 100, x2: 450, y2: 100),
        const OmrLine(x1: 50, y1: 110, x2: 450, y2: 110),
        const OmrLine(x1: 50, y1: 120, x2: 450, y2: 120),
        const OmrLine(x1: 50, y1: 130, x2: 450, y2: 130),
        const OmrLine(x1: 50, y1: 140, x2: 450, y2: 140),
      ];
      final rects = [
        const OmrRect(x: 100, y: 96, width: 8, height: 8),
        const OmrRect(x: 200, y: 116, width: 8, height: 8),
      ];

      final stopwatch = Stopwatch()..start();
      const iterations = 200;
      for (int i = 0; i < iterations; i++) {
        engine.processGeometricElements(
          lines: lines,
          rects: rects,
          title: 'Benchmark Score',
        );
      }
      stopwatch.stop();

      final elapsedMs = stopwatch.elapsedMilliseconds;
      final avgPerIterUs = (stopwatch.elapsedMicroseconds / iterations);
      // ignore: avoid_print
      print(
        '[BENCHMARK] VectorOmrEngine: $iterations iterations took ${elapsedMs}ms, avg: ${avgPerIterUs.toStringAsFixed(2)}us per parse',
      );
      expect(avgPerIterUs, lessThan(10000.0));
    });

    test('3. SchroederReverbEngine / StudioMasterDspChain Benchmark', () {
      final reverb = SchroederReverbEngine(sampleRate: 44100);
      final chain = StudioMasterDspChain();
      final leftIn = Float32List(2048);
      final rightIn = Float32List(2048);
      final leftOut = Float32List(2048);
      final rightOut = Float32List(2048);
      for (int i = 0; i < leftIn.length; i++) {
        leftIn[i] = (i % 32 == 0) ? 0.8 : 0.0;
        rightIn[i] = leftIn[i];
      }

      final stopwatch = Stopwatch()..start();
      const iterations = 500;
      for (int i = 0; i < iterations; i++) {
        reverb.processStereo(leftIn, rightIn, leftOut, rightOut, 2048);
        chain.processMasterBlock(leftOut, rightOut);
      }
      stopwatch.stop();

      final elapsedMs = stopwatch.elapsedMilliseconds;
      final avgPerIterUs = (stopwatch.elapsedMicroseconds / iterations);
      // ignore: avoid_print
      print(
        '[BENCHMARK] Reverb & DSP Chain: $iterations iterations took ${elapsedMs}ms, avg: ${avgPerIterUs.toStringAsFixed(2)}us per 2048-sample block',
      );
      expect(avgPerIterUs, lessThan(15000.0));
    });

    test('4. MemoryAudioSynthesizerService Benchmark', () async {
      final synth = MemoryAudioSynthesizerService();
      final stopwatch = Stopwatch()..start();
      const iterations = 100;
      for (int i = 0; i < iterations; i++) {
        await synth.playNoteTone(
          frequency: 440.0,
          duration: const Duration(milliseconds: 500),
          volume: 0.8,
        );
      }
      stopwatch.stop();

      final elapsedMs = stopwatch.elapsedMilliseconds;
      final avgPerIterUs = (stopwatch.elapsedMicroseconds / iterations);
      // ignore: avoid_print
      print(
        '[BENCHMARK] MemoryAudioSynthesizerService: $iterations iterations took ${elapsedMs}ms, avg: ${avgPerIterUs.toStringAsFixed(2)}us per render',
      );
      expect(avgPerIterUs, lessThan(20000.0));
    });
  });
}
