import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/concurrency/domain/i_heavy_compute_runner.dart';
import 'package:tunner/core/file_system/domain/i_platform_file_gateway.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/practice_recorder/presentation/practice_recorder_controller.dart';

import 'mock_recorder_services.dart';

class _ControlledRecorderService implements IPracticeRecorderService {
  bool _isRecording = false;
  int startCalls = 0;
  int stopCalls = 0;
  String? lastDestinationPath;
  Completer<void>? startGate;
  Completer<String?>? stopGate;
  bool throwOnStop = false;

  final StreamController<double> _amplitudeController =
      StreamController<double>.broadcast();

  @override
  bool get isRecording => _isRecording;

  @override
  Stream<double> get amplitudeStream => _amplitudeController.stream;

  @override
  Future<void> startRecording({required String destinationPath}) async {
    startCalls++;
    lastDestinationPath = destinationPath;
    final gate = startGate;
    if (gate != null) {
      await gate.future;
    }
    _isRecording = true;
  }

  @override
  Future<String?> stopRecording() async {
    stopCalls++;
    if (throwOnStop) {
      _isRecording = false;
      throw StateError('Simulated stopRecording failure');
    }
    final gate = stopGate;
    if (gate != null) {
      final path = await gate.future;
      _isRecording = false;
      return path;
    }
    if (!_isRecording) return null;
    _isRecording = false;
    return lastDestinationPath ?? '/mock/take.wav';
  }

  @override
  Future<void> pauseRecording() async {
    _isRecording = false;
  }

  @override
  Future<void> resumeRecording() async {
    _isRecording = true;
  }

  @override
  void dispose() {
    unawaited(_amplitudeController.close());
  }
}

class _GatedHeavyComputeRunner implements IHeavyComputeRunner {
  Completer<void>? gate;

  @override
  Future<R> run<R>(FutureOr<R> Function() job) async {
    final currentGate = gate;
    if (currentGate != null && !currentGate.isCompleted) {
      await currentGate.future;
    }
    return job();
  }
}

List<double> _sineWave(double freqHz) => List<double>.generate(
  1024,
  (i) => 0.8 * math.sin(2 * math.pi * freqHz * i / 44100.0),
);

void _recordSample(
  PracticeRecorderController controller,
  double pitchHz,
  List<double> pcm,
) {
  controller.recordSampleForMultiTrack(
    pitch: pitchHz,
    cents: 2.5,
    noteName: 'La4',
    isAutoTuneEnabled: false,
    autoTuneTargetHz: 0,
    autoTuneCentsDev: 0,
    autoTuneTargetNote: '--',
    expectedNoteName: null,
    audioSamples: pcm,
    sampleRate: 44100.0,
  );
}

void main() {
  group('PracticeRecorderController AUD-029 stop/start race protection', () {
    test(
      'blocks overlapping startPracticeRecording and togglePracticeRecording while stop is in flight without losing tracks',
      () async {
        final recorder = _ControlledRecorderService();
        final runner = _GatedHeavyComputeRunner();
        final controller = PracticeRecorderController(
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          platformFileGateway: const NoOpPlatformFileGateway(),
          initialTitle: 'Race Test',
          initialBpm: 120,
          recordingPathProvider: () async => '/tmp/aud_029_take_1.wav',
          onNotify: () {},
          onAutoSave: () {},
          heavyComputeRunner: runner,
        );

        await controller.startPracticeRecording();
        expect(recorder.startCalls, 1);
        expect(controller.isAudioRecording, isTrue);

        controller.addWaveformPeak(0.45);
        controller.addWaveformPeak(0.85);
        _recordSample(controller, 440.0, _sineWave(440.0));
        await controller.flushPendingSpectralAnalysis();

        // Enqueue a second spectral job that remains pending until flush during stop.
        runner.gate = Completer<void>();
        await Future<void>.delayed(const Duration(milliseconds: 520));
        _recordSample(controller, 442.0, _sineWave(442.0));

        recorder.stopGate = Completer<String?>();
        final stopFuture = controller.stopPracticeRecording(
          songTitle: 'Race Test',
          bpm: 120,
        );

        // Stopping is in flight: concurrent start/toggle/stop calls must be ignored.
        expect(controller.isStoppingRecording, isTrue);
        expect(controller.isAudioRecording, isFalse);

        await controller.startPracticeRecording();
        await controller.togglePracticeRecording(
          songTitle: 'Race Test',
          bpm: 120,
        );
        await controller.stopPracticeRecording(
          songTitle: 'Race Test',
          bpm: 120,
        );

        expect(recorder.startCalls, 1);
        expect(recorder.stopCalls, 1);
        expect(controller.isAudioRecording, isFalse);
        expect(controller.isStoppingRecording, isTrue);

        // Release stop and pending spectral analysis.
        recorder.stopGate!.complete('/tmp/aud_029_take_1.wav');
        runner.gate!.complete();
        await stopFuture;

        expect(controller.isStoppingRecording, isFalse);
        expect(controller.recordingHistory, hasLength(1));
        expect(controller.multiTrackSession.takes, hasLength(1));

        final savedTake = controller.multiTrackSession.takes.single;
        expect(savedTake.filePath, '/tmp/aud_029_take_1.wav');
        expect(savedTake.waveformPeaks, [0.45, 0.85]);
        expect(savedTake.pitchTrack, hasLength(2));
        expect(savedTake.pitchTrack.first.frequencyHz, 440.0);
        expect(savedTake.pitchTrack.last.frequencyHz, 442.0);
        expect(savedTake.spectralTrack, hasLength(2));

        // After stop completes, a new recording can start normally.
        recorder.stopGate = null;
        await controller.startPracticeRecording();
        expect(recorder.startCalls, 2);
        expect(controller.isAudioRecording, isTrue);

        controller.dispose();
        recorder.dispose();
      },
    );

    test(
      'preserves track snapshots captured before await even if tracks are cleared mid-stop',
      () async {
        final recorder = _ControlledRecorderService();
        final controller = PracticeRecorderController(
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          platformFileGateway: const NoOpPlatformFileGateway(),
          initialTitle: 'Snapshot Test',
          initialBpm: 100,
          recordingPathProvider: () async => '/tmp/aud_029_snapshot.wav',
          onNotify: () {},
          onAutoSave: () {},
        );

        await controller.startPracticeRecording();
        controller.addWaveformPeak(0.7);
        _recordSample(controller, 440.0, _sineWave(440.0));
        await controller.flushPendingSpectralAnalysis();
        await Future<void>.delayed(const Duration(milliseconds: 520));

        recorder.stopGate = Completer<String?>();
        final stopFuture = controller.stopPracticeRecording(
          songTitle: 'Snapshot Test',
          bpm: 100,
        );

        // Mutate live track buffers while stopRecording() is still awaiting.
        controller.clearMultiTrackTracks();
        expect(controller.currentPitchTrack, isEmpty);
        expect(controller.currentSpectralTrack, isEmpty);
        expect(controller.currentWaveformPeaks, isEmpty);

        recorder.stopGate!.complete('/tmp/aud_029_snapshot.wav');
        await stopFuture;

        expect(controller.multiTrackSession.takes, hasLength(1));
        final savedTake = controller.multiTrackSession.takes.single;
        expect(savedTake.waveformPeaks, [0.7]);
        expect(savedTake.pitchTrack, hasLength(1));
        expect(savedTake.spectralTrack, hasLength(1));

        controller.dispose();
        recorder.dispose();
      },
    );

    test(
      'resets stopping guard if recorderService.stopRecording throws',
      () async {
        final recorder = _ControlledRecorderService();
        final controller = PracticeRecorderController(
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          platformFileGateway: const NoOpPlatformFileGateway(),
          initialTitle: 'Error Recovery',
          initialBpm: 120,
          recordingPathProvider: () async => '/tmp/aud_029_error.wav',
          onNotify: () {},
          onAutoSave: () {},
        );

        await controller.startPracticeRecording();
        recorder.throwOnStop = true;

        await expectLater(
          controller.stopPracticeRecording(
            songTitle: 'Error Recovery',
            bpm: 120,
          ),
          throwsA(isA<StateError>()),
        );

        expect(controller.isStoppingRecording, isFalse);
        expect(controller.isAudioRecording, isFalse);

        // Subsequent start must still work.
        recorder.throwOnStop = false;
        await controller.startPracticeRecording();
        expect(controller.isAudioRecording, isTrue);
        expect(recorder.startCalls, 2);

        controller.dispose();
        recorder.dispose();
      },
    );

    test(
      'serializes concurrent startPracticeRecording calls while start is in flight',
      () async {
        final recorder = _ControlledRecorderService()
          ..startGate = Completer<void>();
        final controller = PracticeRecorderController(
          recorderService: recorder,
          playbackService: MockAudioPlaybackService(),
          persistenceService: MemoryPersistenceService(),
          platformFileGateway: const NoOpPlatformFileGateway(),
          initialTitle: 'Concurrent Start',
          initialBpm: 120,
          recordingPathProvider: () async => '/tmp/aud_029_start.wav',
          onNotify: () {},
          onAutoSave: () {},
        );

        final firstStart = controller.startPracticeRecording();
        final secondStart = controller.startPracticeRecording();

        recorder.startGate!.complete();
        await Future.wait([firstStart, secondStart]);

        expect(recorder.startCalls, 1);
        expect(controller.isAudioRecording, isTrue);

        controller.dispose();
        recorder.dispose();
      },
    );
  });
}
