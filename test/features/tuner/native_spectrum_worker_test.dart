import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/radix2_fft_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/features/tuner/data/native_spectrum_worker_ffi.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';

void main() {
  final library = File('build/native/libtunner_dsp.so');

  group('Native spectrum worker', () {
    test(
      'matches Dart Hann FFT magnitudes and publishes each snapshot once',
      () async {
        if (!Platform.isLinux || !library.existsSync()) {
          return;
        }
        const fftSize = 4096;
        const sampleRate = 44100;
        final worker = NativeSpectrumWorkerFfi(
          libraryPath: library.absolute.path,
        );
        addTearDown(worker.dispose);
        expect(worker.isAvailable, isTrue);
        worker.configure(fftSize: fftSize, sampleRate: sampleRate);
        expect(worker.fftSize, fftSize);
        expect(worker.sampleRate, sampleRate);

        final input = Float64List.fromList(
          List<double>.generate(
            fftSize,
            (i) =>
                0.7 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate) +
                0.13 * math.sin(2.0 * math.pi * 1320.0 * i / sampleRate),
          ),
        );
        expect(worker.submit(input, start: 0, length: fftSize), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        final count = worker.readLatest();
        expect(count, fftSize ~/ 2 + 1);
        expect(worker.processingNanoseconds, greaterThan(0));

        final reference = Radix2FftEngine(
          fftSize,
        ).computeMagnitudeSpectrum(input, length: fftSize);
        for (var i = 0; i < count; i++) {
          expect(worker.magnitudes[i], closeTo(reference[i], 1e-9));
        }
        expect(worker.magnitudes.indexOfMax(), closeTo(41, 1));
        expect(
          worker.readLatest(),
          0,
          reason: 'same generation is not replayed',
        );

        final impulse = Float64List(fftSize)..[fftSize ~/ 2] = 0.75;
        expect(worker.submit(impulse, start: 0, length: fftSize), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        expect(worker.readLatest(), fftSize ~/ 2 + 1);
        final impulseReference = Radix2FftEngine(
          fftSize,
        ).computeMagnitudeSpectrum(impulse, length: fftSize);
        for (var i = 0; i < worker.magnitudes.length; i++) {
          expect(worker.magnitudes[i], closeTo(impulseReference[i], 1e-9));
        }

        final silence = Float64List(fftSize);
        silence[0] = double.nan;
        silence[1] = double.infinity;
        expect(worker.submit(silence, start: 0, length: fftSize), isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 25));
        expect(worker.readLatest(), fftSize ~/ 2 + 1);
        expect(worker.magnitudes.every((value) => value == 0.0), isTrue);
      },
    );

    test('invalid geometry stays unavailable without starting a thread', () {
      if (!Platform.isLinux || !library.existsSync()) return;
      final worker = NativeSpectrumWorkerFfi(
        libraryPath: library.absolute.path,
      );
      addTearDown(worker.dispose);
      expect(worker.isAvailable, isTrue);
      worker.configure(fftSize: 2048, sampleRate: 44100);
      expect(worker.fftSize, 0);
      expect(worker.submit(Float64List(2048), start: 0, length: 2048), isFalse);
    });

    test('bounded input queue reports overflow without blocking', () async {
      if (!Platform.isLinux || !library.existsSync()) return;
      final worker = NativeSpectrumWorkerFfi(
        libraryPath: library.absolute.path,
      );
      addTearDown(worker.dispose);
      worker.configure(fftSize: 4096, sampleRate: 44100);
      final samples = Float64List(4096);
      for (var i = 0; i < 1000; i++) {
        worker.submit(samples, start: 0, length: samples.length);
      }
      expect(worker.droppedWindows, greaterThan(0));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(worker.readLatest(), 2049);
    });

    test(
      'sparse spectral sweep matches Dart from low to Nyquist bins',
      () async {
        if (!Platform.isLinux || !library.existsSync()) return;
        const sampleRate = 44100;
        for (final fftSize in <int>[4096, 8192]) {
          final worker = NativeSpectrumWorkerFfi(
            libraryPath: library.absolute.path,
          );
          worker.configure(fftSize: fftSize, sampleRate: sampleRate);
          try {
            final bins = <int>[1, 7, 41, 255, fftSize ~/ 4, fftSize ~/ 2 - 1];
            final input = Float64List.fromList(
              List<double>.generate(fftSize, (sample) {
                var value = 0.0;
                for (final bin in bins) {
                  value +=
                      0.12 * math.sin(2.0 * math.pi * bin * sample / fftSize);
                }
                return value;
              }),
            );
            expect(worker.submit(input, start: 0, length: fftSize), isTrue);
            await Future<void>.delayed(const Duration(milliseconds: 25));
            expect(worker.readLatest(), fftSize ~/ 2 + 1);

            final reference = Radix2FftEngine(
              fftSize,
            ).computeMagnitudeSpectrum(input, length: fftSize);
            for (var bin = 0; bin < reference.length; bin++) {
              expect(
                worker.magnitudes[bin],
                closeTo(reference[bin], 1e-9),
                reason: 'fft=$fftSize bin=$bin',
              );
            }
            for (final bin in bins) {
              expect(worker.magnitudes[bin], greaterThan(0.1));
            }
          } finally {
            worker.dispose();
          }
        }
      },
    );

    test(
      'concurrent publication never exposes a torn spectral snapshot',
      () async {
        if (!Platform.isLinux || !library.existsSync()) return;
        const fftSize = 4096;
        const sampleRate = 44100;
        final worker = NativeSpectrumWorkerFfi(
          libraryPath: library.absolute.path,
        );
        addTearDown(worker.dispose);
        worker.configure(fftSize: fftSize, sampleRate: sampleRate);

        Float64List tone(int bin) => Float64List.fromList(
          List<double>.generate(
            fftSize,
            (sample) => 0.7 * math.sin(2.0 * math.pi * bin * sample / fftSize),
          ),
        );
        final inputs = <Float64List>[tone(41), tone(83)];
        final references = inputs
            .map(
              (input) => Radix2FftEngine(
                fftSize,
              ).computeMagnitudeSpectrum(input, length: fftSize),
            )
            .toList();
        var observed = 0;

        for (var iteration = 0; iteration < 400; iteration++) {
          final input = inputs[iteration % inputs.length];
          worker.submit(input, start: 0, length: fftSize);
          await Future<void>.delayed(const Duration(microseconds: 250));
          final count = worker.readLatest();
          if (count == 0) continue;
          observed++;
          final snapshot = Float64List.fromList(worker.magnitudes);
          expect(
            _matchesAnySpectrum(snapshot, references),
            isTrue,
            reason: 'torn snapshot observed at iteration $iteration',
          );
        }

        expect(observed, greaterThan(0));
      },
    );

    test(
      'sustained bursts survive repeated FFT geometry reconfiguration',
      () async {
        if (!Platform.isLinux || !library.existsSync()) return;
        const sampleRate = 44100;
        const iterations = 10000;
        const geometryInterval = 500;
        const burstSize = 16;
        final geometries = <int>[4096, 8192];
        final inputs = <int, Float64List>{};
        final references = <int, Float64List>{};
        for (final size in geometries) {
          final input = Float64List.fromList(
            List<double>.generate(
              size,
              (sample) => 0.7 * math.sin(2.0 * math.pi * 41 * sample / size),
            ),
          );
          inputs[size] = input;
          references[size] = Radix2FftEngine(
            size,
          ).computeMagnitudeSpectrum(input, length: size);
        }

        final worker = NativeSpectrumWorkerFfi(
          libraryPath: library.absolute.path,
        );
        addTearDown(worker.dispose);
        var activeSize = geometries.first;
        worker.configure(fftSize: activeSize, sampleRate: sampleRate);
        var observedSnapshots = 0;
        var saturatedBursts = 0;

        for (var iteration = 0; iteration < iterations; iteration++) {
          final nextSize = geometries[(iteration ~/ geometryInterval) % 2];
          if (nextSize != activeSize) {
            worker.configure(fftSize: nextSize, sampleRate: sampleRate);
            activeSize = nextSize;
            expect(worker.fftSize, activeSize);
          }

          final input = inputs[activeSize]!;
          for (var submit = 0; submit < burstSize; submit++) {
            worker.submit(input, start: 0, length: activeSize);
          }
          await Future<void>.delayed(const Duration(milliseconds: 1));
          final count = worker.readLatest();
          if (count == 0) continue;
          observedSnapshots++;
          expect(count, activeSize ~/ 2 + 1);
          final expected = references[activeSize]!;
          var exactSnapshot = true;
          for (var bin = 0; bin < count; bin++) {
            if ((worker.magnitudes[bin] - expected[bin]).abs() > 1e-9) {
              exactSnapshot = false;
              break;
            }
          }
          expect(
            exactSnapshot,
            isTrue,
            reason: 'torn or stale snapshot at iteration $iteration',
          );
          if (worker.droppedWindows > saturatedBursts) {
            saturatedBursts = worker.droppedWindows;
          }
        }

        expect(observedSnapshots, greaterThan(iterations ~/ 2));
        expect(saturatedBursts, greaterThan(0));
      },
      timeout: const Timeout(Duration(seconds: 45)),
    );

    test(
      'DSP pipeline observes native snapshots but keeps current-frame Dart output',
      () async {
        if (!Platform.isLinux || !library.existsSync()) return;
        const sampleRate = 44100;
        const blockSamples = 512;
        final worker = NativeSpectrumWorkerFfi(
          libraryPath: library.absolute.path,
        );
        final pipeline = PitchAnalysisPipeline(
          sampleRate: sampleRate,
          spectrumWorker: worker,
        )..setChordRecognitionEnabled(true);
        final referencePipeline = PitchAnalysisPipeline(sampleRate: sampleRate)
          ..setChordRecognitionEnabled(true);
        addTearDown(pipeline.dispose);
        addTearDown(referencePipeline.dispose);

        for (var block = 0; block < 32; block++) {
          final pcm = Uint8List(blockSamples * 2);
          final data = ByteData.sublistView(pcm);
          for (var i = 0; i < blockSamples; i++) {
            final frame = block * blockSamples + i;
            final value =
                0.35 * math.sin(2.0 * math.pi * 440.0 * frame / sampleRate);
            data.setInt16(i * 2, (value * 32767.0).round(), Endian.little);
          }
          final actual = pipeline.processPcm16(pcm);
          final expected = referencePipeline.processPcm16(pcm);
          expect(actual?.confirmedPitchHz, expected?.confirmedPitchHz);
          expect(actual?.clarity, expected?.clarity);
          expect(actual?.rms, expected?.rms);
          expect(actual?.chromaVector, expected?.chromaVector);
          await Future<void>.delayed(const Duration(milliseconds: 2));
        }

        expect(pipeline.nativeSpectrumFramesObserved, greaterThan(0));
        expect(worker.droppedWindows, lessThan(32));
      },
    );

    test(
      'capture worker joins the native thread before stopping its isolate',
      () async {
        if (!Platform.isLinux || !library.existsSync()) return;
        final service = PitchDetectorService(
          inputEngine: MemoryStudioAudioInputEngine(),
          nativeLibraryPath: library.absolute.path,
          useNativeSpectrumWorker: true,
        );
        addTearDown(service.dispose);

        await service.startRecording(sampleRate: 44100);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(service.workerUsingNativeSpectrum, isTrue);
        await service.stopRecording();
        expect(service.workerUsingNativeSpectrum, isFalse);
      },
    );
  });
}

bool _matchesAnySpectrum(Float64List actual, List<Float64List> candidates) {
  for (final candidate in candidates) {
    var matches = true;
    for (var bin = 0; bin < actual.length; bin++) {
      if ((actual[bin] - candidate[bin]).abs() > 1e-9) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

extension on Float64List {
  int indexOfMax() {
    var bestIndex = 0;
    for (var i = 1; i < length; i++) {
      if (this[i] > this[bestIndex]) bestIndex = i;
    }
    return bestIndex;
  }
}
