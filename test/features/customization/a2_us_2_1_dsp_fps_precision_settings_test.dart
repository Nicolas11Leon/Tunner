import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/memory_persistence_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_audio_playback_service.dart';
import 'package:tunner/features/practice_recorder/domain/i_practice_recorder_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/presentation/acoustic_telemetry_bus.dart';
import 'package:tunner/features/tuner_viewmodel.dart';
import 'package:tunner/features/universal_importer/data/universal_score_importer_service.dart';

class _MockPitchService extends IPitchDetectorService {
  @override
  Future<void> startRecording() async {}
  @override
  Future<void> stopRecording() async {}
}

class _MockMetronomeService implements IMetronomeService {
  @override
  void Function(int)? onSubTick;
  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}
  @override
  Future<void> stop() async {}
}

class _MockRecorderService implements IPracticeRecorderService {
  @override
  Stream<double> get amplitudeStream => const Stream.empty();
  @override
  bool get isRecording => false;
  @override
  Future<void> startRecording({required String destinationPath}) async {}
  @override
  Future<void> pauseRecording() async {}
  @override
  Future<void> resumeRecording() async {}
  @override
  Future<String?> stopRecording() async => null;
  @override
  void dispose() {}
}

class _MockPlaybackService implements IAudioPlaybackService {
  @override
  Stream<Duration> get onPositionChanged => const Stream.empty();
  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  bool get isPlaying => false;
  @override
  Future<void> play(String filePath) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setPlaybackRate(double rate) async {}
  @override
  void dispose() {}
}

void main() {
  late TunerViewModel viewModel;

  setUp(() async {
    viewModel = TunerViewModel(
      pitchService: _MockPitchService(),
      metronomeService: _MockMetronomeService(),
      recorderService: _MockRecorderService(),
      playbackService: _MockPlaybackService(),
      persistenceService: MemoryPersistenceService(),
      scoreImporterService: const UniversalScoreImporterService(),
      audioSynthesizerService: MemoryAudioSynthesizerService(),
    );
    await viewModel.isInitialized;
  });

  tearDown(() {
    viewModel.dispose();
  });

  group('A2-US-2.1: DSP, FPS and Precision Settings Tests', () {
    test('centsPrecision correctly configures formatCents decimal places', () {
      // Default precision is 0.1 (high precision -> 2 decimals)
      viewModel.updateStudioCustomizations(
        dspEngineName: 'Tartini DSP 2.1',
        targetRenderFps: 60,
        centsPrecision: 0.1,
      );
      expect(viewModel.centsPrecision, 0.1);
      final formattedPrecise = viewModel.formatCents(3.456);
      expect(formattedPrecise, '+3.46');

      // Low precision (0.5 -> 1 decimal)
      viewModel.updateStudioCustomizations(
        dspEngineName: 'Tartini DSP 2.1',
        targetRenderFps: 60,
        centsPrecision: 0.5,
      );
      expect(viewModel.centsPrecision, 0.5);
      final formattedCoarse = viewModel.formatCents(3.456);
      expect(formattedCoarse, '+3.5');
    });

    test('targetRenderFps updates AcousticTelemetryBus target FPS', () {
      final bus = AcousticTelemetryBus();
      expect(bus.targetRenderFps, 60);

      viewModel.updateStudioCustomizations(
        dspEngineName: 'Tartini DSP 2.1',
        targetRenderFps: 120,
        centsPrecision: 0.1,
      );
      expect(viewModel.targetRenderFps, 120);
      bus.setTargetRenderFps(viewModel.targetRenderFps);
      expect(bus.targetRenderFps, 120);

      bus.setTargetRenderFps(30);
      expect(bus.targetRenderFps, 30);
      bus.dispose();
    });

    test('dspEngineName correctly registers active engine selection', () {
      viewModel.updateStudioCustomizations(
        dspEngineName: 'McLeod Pitch Method (MPM)',
        targetRenderFps: 60,
        centsPrecision: 0.1,
      );
      expect(viewModel.dspEngineName, 'McLeod Pitch Method (MPM)');
    });
  });
}
