import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_matrix_entity.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/audio_profile_preset_entity.dart';
import 'package:tunner/core/audio/infrastructure/audio_matrix_native_controls.dart';
import 'package:tunner/core/audio/infrastructure/audio_profile_preset_matrix_mapper.dart';
import 'package:tunner/core/audio/infrastructure/audio_matrix_channel_gain_plan.dart';
import 'package:tunner/core/audio/infrastructure/audio_matrix_default_devices.dart';
import 'package:tunner/core/audio/infrastructure/studio_master_dsp_chain_factory.dart';

void main() {
  group('AudioProfilePresetMatrixMapper', () {
    test('maps preset-controlled fields and preserves unrelated endpoints', () {
      final input = AudioDeviceEntity.systemDefault();
      final output = AudioDeviceEntity.defaultOutput();
      final original = AudioDeviceMatrixEntity(
        activeInputDevice: input,
        activeOutputDevice: output,
        bufferSize: 256,
        sampleRate: 44100,
        channelRoutings: const {'old': 'cue'},
      );
      const preset = AudioProfilePresetEntity(
        id: 'test',
        name: 'Test',
        description: 'Mapper test',
        sampleRate: 96000,
        bufferSize: 512,
        masterGain: 0.75,
        isMuted: true,
        isDimmed: true,
        isMono: true,
        channelRoutings: {'new': 'master'},
        eqLowDb: 2,
        eqMidDb: -3,
        eqHighDb: 4,
        isEqBypassed: true,
        compThresholdDb: -12,
        compRatio: 4,
        isCompBypassed: true,
        masterLimiterEnabled: false,
        masterLimiterThresholdDb: -1.2,
        masterLimiterReleaseMs: 80,
      );

      final mapped = AudioProfilePresetMatrixMapper.apply(original, preset);

      expect(mapped.sampleRate, 96000);
      expect(mapped.bufferSize, 512);
      expect(mapped.masterGain, 0.75);
      expect(mapped.isMuted, isTrue);
      expect(mapped.isDimmed, isTrue);
      expect(mapped.isMono, isTrue);
      expect(mapped.channelRoutings, {'new': 'master'});
      expect(mapped.eqLowDb, 2);
      expect(mapped.eqMidDb, -3);
      expect(mapped.eqHighDb, 4);
      expect(mapped.isEqBypassed, isTrue);
      expect(mapped.compThresholdDb, -12);
      expect(mapped.compRatio, 4);
      expect(mapped.isCompBypassed, isTrue);
      expect(mapped.masterLimiterEnabled, isFalse);
      expect(mapped.masterLimiterThresholdDb, -1.2);
      expect(mapped.masterLimiterReleaseMs, 80);
      expect(mapped.activeInputDevice, same(input));
      expect(mapped.activeOutputDevice, same(output));
      expect(mapped.availableOutputs, original.availableOutputs);
    });
  });

  group('AudioMatrixNativeControls', () {
    test('projects master, EQ, compressor and mono controls', () {
      final matrix = AudioDeviceMatrixEntity(
        activeInputDevice: AudioDeviceEntity.systemDefault(),
        activeOutputDevice: AudioDeviceEntity.defaultOutput(),
        masterGain: 0.5,
        isDimmed: true,
        isMuted: false,
        eqLowDb: 6,
        eqMidDb: -6,
        eqHighDb: 0,
        isEqBypassed: true,
        compThresholdDb: -8,
        compRatio: 3,
        isCompBypassed: true,
        isMono: true,
      );

      final controls = AudioMatrixNativeControls.fromMatrix(matrix);

      expect(controls.masterGainDb, closeTo(-26.0206, 0.01));
      expect(controls.isMuted, isFalse);
      expect(controls.eqLowLinear, closeTo(1.99526, 0.0001));
      expect(controls.eqMidLinear, closeTo(0.50119, 0.0001));
      expect(controls.eqHighLinear, 1.0);
      expect(controls.isEqBypassed, isTrue);
      expect(controls.compThresholdDb, -8);
      expect(controls.compRatio, 3);
      expect(controls.isCompBypassed, isTrue);
      expect(controls.isMono, isTrue);
    });

    test('projects a muted master to the existing silence floor', () {
      final matrix = AudioDeviceMatrixEntity(
        activeInputDevice: AudioDeviceEntity.systemDefault(),
        activeOutputDevice: AudioDeviceEntity.defaultOutput(),
        isMuted: true,
      );

      expect(AudioMatrixNativeControls.fromMatrix(matrix).masterGainDb, -96.0);
    });
  });

  test('channel gain plan preserves master, cue and mute routing behavior', () {
    final matrix = AudioDeviceMatrixEntity(
      activeInputDevice: AudioDeviceEntity.systemDefault(),
      activeOutputDevice: AudioDeviceEntity.defaultOutput(),
      masterGain: 0.6,
      isDimmed: true,
      channelRoutings: const {
        'master': 'master',
        'cue': 'cue',
        'muted': 'mute',
      },
    );

    expect(AudioMatrixChannelGainPlan.fromMatrix(matrix), {
      'master': 0.06,
      'cue': 0.85,
      'muted': 0.0,
    });
  });

  test('DSP chain factory uses matrix calibration and sample rate', () {
    final matrix = AudioDeviceMatrixEntity(
      activeInputDevice: AudioDeviceEntity.systemDefault(),
      activeOutputDevice: AudioDeviceEntity.defaultOutput(),
      sampleRate: 96000,
      eqLowDb: 3,
      eqMidDb: -2,
      eqHighDb: 1,
      compThresholdDb: -9,
      compRatio: 4,
    );

    final chain = StudioMasterDspChainFactory.create(matrix);

    expect(chain.low.gainDb, 3);
    expect(chain.mid.gainDb, -2);
    expect(chain.high.gainDb, 1);
    expect(chain.dynamics.thresholdDb, -9);
    expect(chain.dynamics.ratio, 4);
  });

  test('default device collaborator returns fallback input and outputs', () {
    expect(AudioMatrixDefaultDevices.inputsOrDefault(const []), hasLength(1));
    expect(AudioMatrixDefaultDevices.outputs().map((device) => device.id), [
      'default_output',
      'cue_headphones',
      'external_dac_usb',
    ]);
  });
}
