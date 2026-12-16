import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/concurrency/domain/i_heavy_compute_runner.dart';
import 'package:tunner/core/concurrency/infrastructure/isolate_heavy_compute_runner.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/acoustic_lab/domain/harmonic_series_analyzer.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_controller.dart';

import 'mock_recorder_services.dart';

class _GateHeavyComputeRunner implements IHeavyComputeRunner {
  final Completer<void> releaseFirst = Completer<void>();
  int calls = 0;

  @override
  Future<R> run<R>(FutureOr<R> Function() job) async {
    if (calls++ == 0) await releaseFirst.future;
    return job();
  }
}

PracticeRecorderController _createController({
  IHeavyComputeRunner runner = const InlineHeavyComputeRunner(),
}) => PracticeRecorderController(
  recorderService: MockPracticeRecorderService(),
  playbackService: MockAudioPlaybackService(),
  persistenceService: MemoryPersistenceService(),
  platformFileGateway: const NoOpPlatformFileGateway(),
  initialTitle: 'Queue test',
  initialBpm: 120,
  recordingPathProvider: () async => '/tmp/spectral_queue_test.wav',
  onNotify: () {},
  onAutoSave: () {},
  heavyComputeRunner: runner,
);

void _record(
  PracticeRecorderController controller,
  double pitch,
  List<double>? pcm,
) {
  controller.recordSampleForMultiTrack(
    pitch: pitch,
    cents: 0,
    noteName: 'La4',
    isAutoTuneEnabled: false,
    autoTuneTargetHz: 0,
    autoTuneCentsDev: 0,
    autoTuneTargetNote: '--',
    expectedNoteName: null,
    audioSamples: pcm,
    sampleRate: 44100,
  );
}

void main() {
  group('PracticeRecorder spectral queue', () {
    test(
      'isolate result matches synchronous timbre and stop drains before snapshot',
      () async {
        final controller = _createController(
          runner: const IsolateHeavyComputeRunner(),
        );
        const rate = 44100.0;
        const fundamental = 440.0;
        final pcm = List<double>.generate(
          1024,
          (i) => 0.8 * math.sin(2 * math.pi * fundamental * i / rate),
        );
        final expected = const HarmonicSeriesAnalyzer(
          maxHarmonics: 8,
        ).analyze(fundamentalHz: fundamental, samples: pcm, sampleRate: rate);

        await controller.startPracticeRecording();
        _record(controller, fundamental, pcm);
        await Future<void>.delayed(const Duration(milliseconds: 510));
        await controller.stopPracticeRecording(songTitle: 'Test', bpm: 120);

        final spectral =
            controller.multiTrackSession.takes.single.spectralTrack;
        expect(spectral, hasLength(1));
        expect(
          spectral.single.spectralCentroidHz,
          closeTo(expected.spectralCentroidHz, 1e-9),
        );
        expect(
          spectral.single.thdPercent,
          closeTo(expected.totalHarmonicDistortionPercent, 1e-9),
        );
        controller.dispose();
      },
    );

    test(
      'preserves pitch and retains only active plus latest pending analysis',
      () async {
        final runner = _GateHeavyComputeRunner();
        final controller = _createController(runner: runner);
        final pcm = List<double>.generate(
          1024,
          (i) => math.sin(2 * math.pi * 440 * i / 44100),
        );
        await controller.startPracticeRecording();

        _record(controller, 440, pcm);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        _record(controller, 441, pcm);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        _record(controller, 442, pcm);

        expect(controller.queuedSpectralJobs, lessThanOrEqualTo(2));
        expect(controller.replacedSpectralJobs, 1);
        runner.releaseFirst.complete();
        await controller.flushPendingSpectralAnalysis();

        expect(runner.calls, 2);
        expect(controller.currentPitchTrack, hasLength(3));
        expect(controller.currentSpectralTrack, hasLength(2));
        expect(
          controller.currentSpectralTrack.last.timeMs,
          greaterThan(controller.currentSpectralTrack.first.timeMs),
        );
        controller.dispose();
      },
    );

    test(
      'clear invalidates an in-flight spectral result from the old generation',
      () async {
        final runner = _GateHeavyComputeRunner();
        final controller = _createController(runner: runner);
        _record(controller, 440, List<double>.filled(1024, 0.25));
        controller.clearMultiTrackTracks();
        runner.releaseFirst.complete();
        await controller.flushPendingSpectralAnalysis();

        expect(controller.currentPitchTrack, isEmpty);
        expect(controller.currentSpectralTrack, isEmpty);
        controller.dispose();
      },
    );

    test('missing PCM records pitch without inventing spectral data', () async {
      final controller = _createController();
      _record(controller, 440, null);

      expect(controller.currentPitchTrack, hasLength(1));
      expect(controller.currentSpectralTrack, isEmpty);
      expect(controller.queuedSpectralJobs, 0);
      controller.dispose();
    });
  });
}
