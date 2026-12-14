import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/audio_matrix_hardware_restore.dart';

void main() {
  group('AudioProfilePresetEntity & ChannelCalibration Tests', () {
    test(
      'Verify all 5 built-in Pro presets exist and have correct configurations',
      () {
        final presets = AudioProfilePresetEntity.builtInPresets;
        expect(presets.length, equals(5));

        // 1. Low-Latency Live
        final live = AudioProfilePresetEntity.lowLatencyLive;
        expect(live.id, equals('low_latency_live'));
        expect(live.bufferSize, equals(64));
        expect(live.sampleRate, equals(48000));
        expect(live.isEqBypassed, isTrue);

        // 2. Studio Mastering 48kHz
        final mastering = AudioProfilePresetEntity.studioMastering48khz;
        expect(mastering.id, equals('studio_mastering_48khz'));
        expect(mastering.bufferSize, equals(512));
        expect(mastering.sampleRate, equals(48000));
        expect(mastering.eqLowDb, equals(1.5));
        expect(mastering.compRatio, equals(3.0));

        // 3. Club DJ Dual-Output
        final dj = AudioProfilePresetEntity.clubDjDualOutput;
        expect(dj.id, equals('club_dj_dual_output'));
        expect(dj.channelRoutings['dj_deck_a'], equals('master'));
        expect(dj.channelRoutings['dj_deck_b'], equals('cue'));
        expect(dj.channelCalibrations['dj_deck_a']?.trimDb, equals(0.0));

        // 4. Headphone Binaural Practice
        final headphone = AudioProfilePresetEntity.headphoneBinauralPractice;
        expect(headphone.id, equals('headphone_binaural_practice'));
        expect(
          headphone.channelCalibrations['instrument_note']?.stereoWidth,
          equals(1.4),
        );
        expect(headphone.binauralPannerEnabled, isTrue);
        expect(headphone.binauralPannerAzimuthDegrees, equals(0.0));
        expect(headphone.channelRoutings, {
          'instrument_note': 'master',
          'practice_take': 'master',
        });

        // 5. Power Saver
        final power = AudioProfilePresetEntity.powerSaver;
        expect(power.id, equals('power_saver'));
        expect(power.binauralPannerEnabled, isFalse);
        expect(power.bufferSize, equals(1024));
        expect(power.sampleRate, equals(44100));
      },
    );

    test(
      'JSON roundtrip serialization for AudioProfilePresetEntity and ChannelCalibration',
      () {
        final calibration = ChannelCalibrationEntity(
          trimDb: -2.5,
          pan: 0.25,
          stereoWidth: 1.2,
          latencyOffsetMs: 5.0,
        );

        final preset = AudioProfilePresetEntity(
          id: 'custom_test_preset',
          name: 'Custom Test Preset',
          description: 'Testing serialization',
          sampleRate: 48000,
          bufferSize: 256,
          masterGain: 0.9,
          eqLowDb: 2.0,
          channelRoutings: {'test_ch': 'master'},
          channelCalibrations: {'test_ch': calibration},
        );

        final jsonMap = preset.toJson();
        final restored = AudioProfilePresetEntity.fromJson(jsonMap);

        expect(restored.id, equals(preset.id));
        expect(restored.name, equals(preset.name));
        expect(restored.bufferSize, equals(preset.bufferSize));
        expect(restored.sampleRate, equals(preset.sampleRate));
        expect(restored.eqLowDb, equals(preset.eqLowDb));
        expect(restored.channelRoutings['test_ch'], equals('master'));
        expect(restored.channelCalibrations['test_ch']?.trimDb, equals(-2.5));
        expect(restored.channelCalibrations['test_ch']?.pan, equals(0.25));
        expect(
          restored.channelCalibrations['test_ch']?.stereoWidth,
          equals(1.2),
        );
        expect(
          restored.channelCalibrations['test_ch']?.latencyOffsetMs,
          equals(5.0),
        );
        expect(restored.binauralPannerEnabled, isFalse);
        expect(restored.binauralPannerAzimuthDegrees, equals(0.0));
      },
    );
  });

  test(
    'matrix JSON preserves panner state and defaults old files to bypass',
    () {
      final defaults = AudioDeviceMatrixEntity.fromJson({});
      expect(defaults.binauralPannerEnabled, isFalse);
      expect(defaults.binauralPannerAzimuthDegrees, equals(0.0));

      final enabled = defaults.copyWith(
        binauralPannerEnabled: true,
        binauralPannerAzimuthDegrees: -90.0,
      );
      final restored = AudioDeviceMatrixEntity.fromJson(enabled.toJson());
      expect(restored.binauralPannerEnabled, isTrue);
      expect(restored.binauralPannerAzimuthDegrees, equals(-90.0));
      expect(
        () => defaults.copyWith(binauralPannerAzimuthDegrees: 181.0),
        throwsArgumentError,
      );
      expect(
        AudioProfilePresetEntity.fromJson({
          'binauralPannerAzimuthDegrees': double.nan,
        }).binauralPannerAzimuthDegrees,
        0.0,
      );
    },
  );

  test('hardware restore retains saved panner preferences', () {
    final current = AudioDeviceMatrixEntity.defaultConfiguration();
    final saved = current.copyWith(
      binauralPannerEnabled: true,
      binauralPannerAzimuthDegrees: -45.0,
    );
    final restored = AudioMatrixHardwareRestore.preferences(
      current,
      saved,
      current.gainRamp,
    );
    expect(restored.binauralPannerEnabled, isTrue);
    expect(restored.binauralPannerAzimuthDegrees, equals(-45.0));
    expect(restored.channelRoutings['instrument_note'], equals('master'));
  });

  group('StudioAudioDeviceMatrixService Atomic Apply and Rollback Tests', () {
    late MemoryStudioAudioEngine outputEngine;
    late MemoryStudioAudioInputEngine inputEngine;
    late StudioAudioDeviceMatrixService matrixService;

    setUp(() {
      outputEngine = MemoryStudioAudioEngine();
      inputEngine = MemoryStudioAudioInputEngine();
      matrixService = StudioAudioDeviceMatrixService(
        outputEngine: outputEngine,
        inputEngine: inputEngine,
        headless: true,
      );
    });

    tearDown(() {
      matrixService.dispose();
    });

    test(
      'Atomic application of AudioProfilePresetEntity updates matrix successfully',
      () async {
        expect(matrixService.matrix.bufferSize, equals(256));

        await matrixService.applyAudioProfilePreset(
          AudioProfilePresetEntity.lowLatencyLive,
        );

        expect(matrixService.matrix.bufferSize, equals(64));
        expect(matrixService.matrix.sampleRate, equals(48000));
        expect(matrixService.matrix.isEqBypassed, isTrue);
      },
    );

    test(
      'Rollback restores previous matrix state after applying preset',
      () async {
        final initialBufferSize = matrixService.matrix.bufferSize;
        expect(initialBufferSize, equals(256));

        await matrixService.applyAudioProfilePreset(
          AudioProfilePresetEntity.powerSaver,
        );
        expect(matrixService.matrix.bufferSize, equals(1024));

        await matrixService.rollbackAudioProfilePreset();
        expect(matrixService.matrix.bufferSize, equals(initialBufferSize));
      },
    );
  });
}
