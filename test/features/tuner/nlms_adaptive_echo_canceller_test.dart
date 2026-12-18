import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/ffi/native_dsp_ffi_bridge.dart';
import 'package:tunner/features/audio_synthesizer/data/memory_audio_synthesizer_service.dart';
import 'package:tunner/features/instrument/data/instrument_transposition_service.dart';
import 'package:tunner/features/metronome/domain/i_metronome_service.dart';
import 'package:tunner/features/persistence/data/json_local_persistence_service.dart';
import 'package:tunner/features/practice_evaluator/data/practice_evaluator_service.dart';
import 'package:tunner/features/practice_recorder/data/audio_playback_service.dart';
import 'package:tunner/features/practice_recorder/data/practice_recorder_service.dart';
import 'package:tunner/features/tuner/domain/i_pitch_detector_service.dart';
import 'package:tunner/features/tuner/domain/nlms_adaptive_echo_canceller.dart';
import 'package:tunner/features/tuner/domain/pitch_analysis_pipeline.dart';
import 'package:tunner/features/tuner_viewmodel.dart';

class _SpyPitchDetectorService extends IPitchDetectorService {
  final List<bool> aecStates = [];

  @override
  Future<void> startRecording() async {}

  @override
  Future<void> stopRecording() async {}

  @override
  void setAecEnabled(bool enabled) {
    aecStates.add(enabled);
  }
}

class _StubMetronomeService implements IMetronomeService {
  @override
  void Function(int currentSubTick)? onSubTick;

  @override
  Future<void> start(int bpm, {int ticksPerMeasure = 16}) async {}

  @override
  Future<void> stop() async {}
}

Uint8List _encodePcm16Mono(Float64List samples) {
  final bytes = Uint8List(samples.length * 2);
  final bd = ByteData.sublistView(bytes);
  for (int i = 0; i < samples.length; i++) {
    final s = (samples[i].clamp(-1.0, 1.0) * 32767.0).round();
    bd.setInt16(i * 2, s, Endian.little);
  }
  return bytes;
}

void main() {
  group('NlmsAdaptiveEchoCanceller Convergence & Double-Talk Tests', () {
    test('Disabled by default (opt-in) leaves mic signal untouched', () {
      final aec = NlmsAdaptiveEchoCanceller();
      expect(aec.isEnabled, isFalse);

      final mic = Float64List.fromList([0.25, -0.5, 0.75, -0.1]);
      final ref = Float32List.fromList([0.5, 0.5, 0.5, 0.5]);
      aec.processFloat64InPlace(mic, explicitReference: ref);

      expect(mic[0], closeTo(0.25, 1e-6));
      expect(mic[1], closeTo(-0.5, 1e-6));
      expect(mic[2], closeTo(0.75, 1e-6));
      expect(mic[3], closeTo(-0.1, 1e-6));
    });

    test(
      'Pure Dart NLMS converges on synthetic multi-tap acoustic echo (>20 dB ERLE)',
      () {
        final aec = NlmsAdaptiveEchoCanceller(
          tapCount: 256,
          stepSize: 0.5,
          dtdThreshold: 1.5,
          enabled: true,
        );

        const int blockLen = 256;
        const int totalBlocks = 30;
        final delayLine = Float64List(64);
        int delayIdx = 0;
        int rng = 0x12345678;

        double rawEchoEnergy = 0.0;
        double residualEnergy = 0.0;

        for (int b = 0; b < totalBlocks; b++) {
          final ref = Float32List(blockLen);
          final mic = Float64List(blockLen);

          for (int i = 0; i < blockLen; i++) {
            rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF;
            final double white = ((rng & 0xFFFF) / 32768.0) - 1.0;
            final double x = 0.4 * white;
            ref[i] = x;

            delayLine[delayIdx] = x;
            final d12 = delayLine[(delayIdx + 64 - 12) & 63];
            final d27 = delayLine[(delayIdx + 64 - 27) & 63];
            delayIdx = (delayIdx + 1) & 63;

            mic[i] = 0.6 * d12 - 0.25 * d27;
            if (b >= totalBlocks - 4) {
              rawEchoEnergy += mic[i] * mic[i];
            }
          }

          aec.processFloat64InPlace(mic, explicitReference: ref);

          if (b >= totalBlocks - 4) {
            for (int i = 0; i < blockLen; i++) {
              residualEnergy += mic[i] * mic[i];
            }
          }
        }

        final erleDb =
            10.0 * math.log(rawEchoEnergy / residualEnergy) / math.ln10;
        expect(erleDb, greaterThan(20.0));
        expect(aec.erleDb, greaterThan(15.0));

        aec.reset();
        expect(aec.erleDb, equals(0.0));
      },
    );

    test('Double-Talk Detector preserves near-end 440 Hz tone during echo', () {
      final aec = NlmsAdaptiveEchoCanceller(
        tapCount: 256,
        stepSize: 0.5,
        dtdThreshold: 1.2,
        enabled: true,
      );

      const int sampleRate = 44100;
      const int blockLen = 512;
      final delayLine = Float64List(64);
      int delayIdx = 0;
      int rng = 0x55AA1234;

      for (int b = 0; b < 20; b++) {
        final ref = Float32List(blockLen);
        final mic = Float64List(blockLen);
        for (int i = 0; i < blockLen; i++) {
          rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF;
          final x = 0.35 * (((rng & 0xFFFF) / 32768.0) - 1.0);
          ref[i] = x;
          delayLine[delayIdx] = x;
          final d10 = delayLine[(delayIdx + 64 - 10) & 63];
          delayIdx = (delayIdx + 1) & 63;
          mic[i] = 0.5 * d10;
        }
        aec.processFloat64InPlace(mic, explicitReference: ref);
      }

      final ref = Float32List(blockLen);
      final mic = Float64List(blockLen);
      final expectedNearEnd = Float64List(blockLen);
      for (int i = 0; i < blockLen; i++) {
        rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF;
        final x = 0.35 * (((rng & 0xFFFF) / 32768.0) - 1.0);
        ref[i] = x;
        delayLine[delayIdx] = x;
        final d10 = delayLine[(delayIdx + 64 - 10) & 63];
        delayIdx = (delayIdx + 1) & 63;

        final nearEnd = 0.5 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate);
        expectedNearEnd[i] = nearEnd;
        mic[i] = nearEnd + 0.5 * d10;
      }

      aec.processFloat64InPlace(mic, explicitReference: ref);

      double diffEnergy = 0.0;
      double nearEnergy = 0.0;
      for (int i = 0; i < blockLen; i++) {
        final diff = mic[i] - expectedNearEnd[i];
        diffEnergy += diff * diff;
        nearEnergy += expectedNearEnd[i] * expectedNearEnd[i];
      }
      final snrDb = 10.0 * math.log(nearEnergy / diffEnergy) / math.ln10;
      expect(snrDb, greaterThan(15.0));
    });

    test('Native C11 FFI AEC converges when libtunner_dsp.so is available', () {
      final dylibPath = '${Directory.current.path}/build/dsp/libtunner_dsp.so';
      if (!File(dylibPath).existsSync()) {
        return;
      }
      final bridge = NativeDspFfiBridge(customLibraryPath: dylibPath);
      addTearDown(bridge.dispose);
      expect(bridge.isNativeAvailable, isTrue);

      final aec = NlmsAdaptiveEchoCanceller(
        tapCount: 256,
        stepSize: 0.5,
        dtdThreshold: 1.5,
        enabled: true,
        bridge: bridge,
      );

      const int blockLen = 256;
      final delayLine = Float64List(64);
      int delayIdx = 0;
      int rng = 0xCAFEBABE;
      double rawEchoEnergy = 0.0;
      double residualEnergy = 0.0;

      for (int b = 0; b < 30; b++) {
        final ref = Float32List(blockLen);
        final mic = Float64List(blockLen);
        for (int i = 0; i < blockLen; i++) {
          rng = (rng * 1664525 + 1013904223) & 0x7FFFFFFF;
          final x = 0.4 * (((rng & 0xFFFF) / 32768.0) - 1.0);
          ref[i] = x;
          delayLine[delayIdx] = x;
          final d15 = delayLine[(delayIdx + 64 - 15) & 63];
          delayIdx = (delayIdx + 1) & 63;
          mic[i] = 0.55 * d15;
          if (b >= 26) rawEchoEnergy += mic[i] * mic[i];
        }
        aec.processFloat64InPlace(mic, explicitReference: ref);
        if (b >= 26) {
          for (int i = 0; i < blockLen; i++) {
            residualEnergy += mic[i] * mic[i];
          }
        }
      }

      final erleDb =
          10.0 * math.log(rawEchoEnergy / residualEnergy) / math.ln10;
      expect(erleDb, greaterThan(20.0));
    });
  });

  group('PitchAnalysisPipeline + TunerViewModel AEC Integration', () {
    test(
      'Pipeline with AEC cancels loud 1046.5 Hz bleed and locks onto 440 Hz',
      () {
        const int sampleRate = 44100;
        const int blockLen = 512;
        const int totalBlocks = 24;

        final pipelineNoAec = PitchAnalysisPipeline(sampleRate: sampleRate);
        final pipelineWithAec = PitchAnalysisPipeline(sampleRate: sampleRate)
          ..setAecEnabled(true);

        final delayLine = Float64List(64);
        int delayIdx = 0;
        int sampleCursor = 0;

        double? lastPitchNoAec;
        double? lastPitchWithAec;

        for (int b = 0; b < totalBlocks; b++) {
          final ref = Float32List(blockLen);
          final mic = Float64List(blockLen);

          for (int i = 0; i < blockLen; i++) {
            final t = (sampleCursor + i) / sampleRate;
            final x =
                0.45 * math.sin(2.0 * math.pi * 1046.5 * t) +
                0.25 * math.sin(2.0 * math.pi * 1568.0 * t);
            ref[i] = x;

            delayLine[delayIdx] = x;
            final delayedEcho = delayLine[(delayIdx + 64 - 8) & 63];
            delayIdx = (delayIdx + 1) & 63;

            final instrument = (b >= 10)
                ? 0.28 * math.sin(2.0 * math.pi * 440.0 * t)
                : 0.0;
            mic[i] = instrument + 0.7 * delayedEcho;
          }
          sampleCursor += blockLen;

          final pcmBytes = _encodePcm16Mono(mic);
          final outNoAec = pipelineNoAec.processPcm16(pcmBytes);
          if (outNoAec?.confirmedPitchHz != null) {
            lastPitchNoAec = outNoAec!.confirmedPitchHz;
          }

          final outWithAec = pipelineWithAec.processPcm16(
            pcmBytes,
            aecReference: ref,
          );
          if (outWithAec?.confirmedPitchHz != null) {
            lastPitchWithAec = outWithAec!.confirmedPitchHz;
          }
        }

        expect(lastPitchNoAec, isNotNull);
        expect((lastPitchNoAec! - 440.0).abs(), greaterThan(100.0));

        expect(lastPitchWithAec, isNotNull);
        expect(lastPitchWithAec!, closeTo(440.0, 5.0));
      },
    );

    test(
      'TunerViewModel exposes opt-in adaptive AEC toggle wired to pitchService',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('tunner_aec_vm_');
        final pitchService = _SpyPitchDetectorService();
        final viewModel = TunerViewModel(
          pitchService: pitchService,
          metronomeService: _StubMetronomeService(),
          audioSynthesizerService: MemoryAudioSynthesizerService(),
          evaluatorService: PracticeEvaluatorService(),
          transpositionService: InstrumentTranspositionService(),
          recorderService: PracticeRecorderService(),
          playbackService: AudioPlaybackService(),
          persistenceService: JsonLocalPersistenceService(
            documentsPathProvider: () async => tempDir.path,
          ),
        );
        addTearDown(() async {
          viewModel.dispose();
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
        await viewModel.isInitialized;

        expect(viewModel.isAdaptiveAecEnabled, isFalse);

        viewModel.setAdaptiveAecEnabled(true);
        expect(viewModel.isAdaptiveAecEnabled, isTrue);
        expect(pitchService.aecStates, equals([true]));

        viewModel.setAdaptiveAecEnabled(false);
        expect(viewModel.isAdaptiveAecEnabled, isFalse);
        expect(pitchService.aecStates, equals([true, false]));
      },
    );
  });
}
