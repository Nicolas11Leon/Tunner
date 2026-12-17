import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/domain/i_native_audio_engine_port.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

class _FakeNativeEngineFfi implements NativeAudioEngineFfi {
  bool nativeAvailable = true;
  double? lastMasterGainDb;
  bool? lastMasterMute;
  bool? lastMasterLimiterEnabled;
  double? lastMasterLimiterThresholdDb;
  double? lastMasterLimiterReleaseMs;
  bool? lastMasterLimiterMultibandEnabled;
  bool? lastMasterCaptureEnabled;
  bool? lastMasterMono;
  final List<Map<String, Object>> binauralCommands = [];

  @override
  bool get isNativeAvailable => nativeAvailable;

  @override
  int setMasterGainDb(double gainDb, {double rampMs = 5.0}) {
    lastMasterGainDb = gainDb;
    return 0;
  }

  @override
  int setMasterMute(bool muted) {
    lastMasterMute = muted;
    return 0;
  }

  @override
  int setMasterLimiter({
    required bool enabled,
    double thresholdDb = -0.3,
    double releaseMs = 50.0,
  }) {
    lastMasterLimiterEnabled = enabled;
    lastMasterLimiterThresholdDb = thresholdDb;
    lastMasterLimiterReleaseMs = releaseMs;
    return 0;
  }

  @override
  int setMasterLimiterMultiband(bool enabled) {
    lastMasterLimiterMultibandEnabled = enabled;
    return 0;
  }

  @override
  int setMasterCaptureEnabled(bool enabled) {
    lastMasterCaptureEnabled = enabled;
    return 0;
  }

  @override
  int readMasterCapturePcm(
    Float32List leftOut,
    Float32List rightOut,
    int maxFrames,
  ) {
    return 0;
  }

  @override
  int setMasterMono(bool mono) {
    lastMasterMono = mono;
    return 0;
  }

  @override
  int setChannelBinauralPanner(
    String channelId, {
    required bool enabled,
    required double azimuthDegrees,
    double rampMs = 5.0,
  }) {
    binauralCommands.add({
      'channelId': channelId,
      'enabled': enabled,
      'azimuthDegrees': azimuthDegrees,
    });
    return 0;
  }

  @override
  List<AudioDeviceEntity> listPlaybackDevices() => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => 0;
}

class _ProviderOutput extends MemoryStudioAudioEngine
    implements INativeAudioEngineProvider {
  _ProviderOutput(this.nativeEngine);
  @override
  final INativeAudioEnginePort nativeEngine;
}

void main() {
  test(
    'provider exposes native controls to the matrix without feature imports',
    () async {
      final native = _FakeNativeEngineFfi();
      final output = _ProviderOutput(native);
      final input = MemoryStudioAudioInputEngine();
      final matrix = StudioAudioDeviceMatrixService(
        outputEngine: output,
        inputEngine: input,
        headless: true,
      );
      matrix.toggleMono();
      expect(native.lastMasterMono, isTrue);
      matrix.dispose();
      await output.dispose();
      input.dispose();
    },
  );
  group('StudioAudioDeviceMatrixService to NativeAudioEngineFfi Wiring', () {
    late MemoryStudioAudioEngine outputEngine;
    late MemoryStudioAudioInputEngine inputEngine;
    late _FakeNativeEngineFfi fakeNativeEngine;
    late StudioAudioDeviceMatrixService matrixService;

    setUp(() {
      outputEngine = MemoryStudioAudioEngine();
      inputEngine = MemoryStudioAudioInputEngine();
      fakeNativeEngine = _FakeNativeEngineFfi();
      matrixService = StudioAudioDeviceMatrixService(
        outputEngine: outputEngine,
        inputEngine: inputEngine,
        nativeAudioEngine: fakeNativeEngine,
        headless: true,
      );
    });

    tearDown(() {
      matrixService.dispose();
      unawaited(outputEngine.dispose());
      inputEngine.dispose();
    });

    test('propagates mono to the explicitly injected native engine', () {
      matrixService.toggleMono();
      expect(fakeNativeEngine.lastMasterMono, isTrue);
      matrixService.toggleMono();
      expect(fakeNativeEngine.lastMasterMono, isFalse);
    });

    test(
      'preset activates practice tracks and rollback restores bypass',
      () async {
        await matrixService.applyAudioProfilePreset(
          AudioProfilePresetEntity.headphoneBinauralPractice,
        );
        expect(
          fakeNativeEngine.binauralCommands
              .skip(fakeNativeEngine.binauralCommands.length - 2)
              .toList(),
          [
            {
              'channelId': 'instrument_note',
              'enabled': true,
              'azimuthDegrees': 0.0,
            },
            {
              'channelId': 'practice_take',
              'enabled': true,
              'azimuthDegrees': 0.0,
            },
          ],
        );

        await matrixService.rollbackAudioProfilePreset();
        expect(
          fakeNativeEngine.binauralCommands
              .skip(fakeNativeEngine.binauralCommands.length - 2)
              .map((command) => command['enabled']),
          [false, false],
        );
      },
    );

    test('propagates masterGain changes to native engine as dB', () {
      matrixService.setMasterGain(0.5);
      expect(fakeNativeEngine.lastMasterGainDb, isNotNull);
      expect(fakeNativeEngine.lastMasterGainDb, closeTo(-6.02, 0.1));
    });

    test('propagates mute toggle to native engine', () {
      expect(fakeNativeEngine.lastMasterMute, isFalse);
      matrixService.toggleMute();
      expect(fakeNativeEngine.lastMasterMute, isTrue);
      matrixService.toggleMute();
      expect(fakeNativeEngine.lastMasterMute, isFalse);
    });

    test('propagates dim toggle (effective gain -20dB) to native engine', () {
      matrixService.setMasterGain(1.0);
      matrixService.toggleDim(); // Dim makes effective gain 0.1 (-20 dB)
      expect(fakeNativeEngine.lastMasterGainDb, closeTo(-20.0, 0.1));
    });

    test('propagates masterLimiter configuration to native engine', () {
      matrixService.setMasterLimiter(
        enabled: true,
        thresholdDb: -1.0,
        releaseMs: 100.0,
      );
      expect(fakeNativeEngine.lastMasterLimiterEnabled, isTrue);
      expect(fakeNativeEngine.lastMasterLimiterThresholdDb, equals(-1.0));
      expect(fakeNativeEngine.lastMasterLimiterReleaseMs, equals(100.0));
    });

    test(
      'propagates opt-in masterLimiterMultiband to native engine and matrix state',
      () {
        expect(matrixService.matrix.masterLimiterMultibandEnabled, isFalse);
        matrixService.setMasterLimiterMultiband(true);
        expect(matrixService.matrix.masterLimiterMultibandEnabled, isTrue);
        expect(fakeNativeEngine.lastMasterLimiterMultibandEnabled, isTrue);

        matrixService.setMasterLimiterMultiband(false);
        expect(matrixService.matrix.masterLimiterMultibandEnabled, isFalse);
        expect(fakeNativeEngine.lastMasterLimiterMultibandEnabled, isFalse);
      },
    );

    test(
      'AudioProfilePresetEntity and AudioDeviceMatrixEntity default multiband off and round-trip JSON',
      () {
        const preset = AudioProfilePresetEntity.studioMastering48khz;
        expect(preset.masterLimiterMultibandEnabled, isFalse);
        final decodedPreset = AudioProfilePresetEntity.fromJson(
          preset.toJson(),
        );
        expect(decodedPreset.masterLimiterMultibandEnabled, isFalse);

        final enabledPreset = preset.copyWith(
          masterLimiterMultibandEnabled: true,
        );
        expect(
          AudioProfilePresetEntity.fromJson(
            enabledPreset.toJson(),
          ).masterLimiterMultibandEnabled,
          isTrue,
        );

        final updatedMatrix = matrixService.matrix.copyWith(
          masterLimiterMultibandEnabled: true,
        );
        final roundTripped = updatedMatrix.toJson();
        expect(roundTripped['masterLimiterMultibandEnabled'], isTrue);
      },
    );

    test(
      'propagates start/stop master recording to native engine capture toggle',
      () async {
        final tmpDir = Directory.systemTemp.createTempSync(
          'tunner_matrix_test_',
        );
        final path = '${tmpDir.path}/master_take.wav';

        await matrixService.startMasterRecording(path);
        expect(fakeNativeEngine.lastMasterCaptureEnabled, isTrue);

        await matrixService.stopMasterRecording();
        expect(fakeNativeEngine.lastMasterCaptureEnabled, isFalse);

        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
