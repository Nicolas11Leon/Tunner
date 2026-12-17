import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_device_entity.dart';
import 'package:tunner/core/audio/domain/i_native_audio_engine_port.dart';
import 'package:tunner/core/audio/infrastructure/audio_matrix_hardware_restore.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';

class _SpyNativeEngine implements INativeAudioEnginePort {
  _SpyNativeEngine({this.captureDevices = const []});

  final List<AudioDeviceEntity> captureDevices;
  final List<String> selectedInputs = [];
  String _selectedInput = 'default';

  @override
  bool get isNativeAvailable => true;

  @override
  List<AudioDeviceEntity> listCaptureDevices() => captureDevices;

  @override
  int selectInputDevice(String deviceId) {
    selectedInputs.add(deviceId);
    if (deviceId == '__missing__') return -2;
    _selectedInput = deviceId.isEmpty ? 'default' : deviceId;
    return 0;
  }

  @override
  String getSelectedInputDevice() => _selectedInput;

  @override
  List<AudioDeviceEntity> listPlaybackDevices() => [
    AudioDeviceEntity.defaultOutput(),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => 0;
}

class _NativeBackedOutput extends MemoryStudioAudioEngine
    implements INativeAudioEngineProvider {
  _NativeBackedOutput(this.nativeEngine);

  @override
  final INativeAudioEnginePort nativeEngine;
}

void main() {
  group('DSP-16 hot-swap audio input device', () {
    test(
      'StudioAudioDeviceMatrixService forwards selectInputDevice to native port and preserves matrix state',
      () async {
        final spy = _SpyNativeEngine(
          captureDevices: [
            AudioDeviceEntity.systemDefault(),
            const AudioDeviceEntity(
              id: 'mock_scarlett_usb',
              label: 'Focusrite Scarlett USB',
              direction: AudioDeviceDirection.input,
            ),
          ],
        );
        final output = _NativeBackedOutput(spy);
        final input = MemoryStudioAudioInputEngine();
        final matrix = StudioAudioDeviceMatrixService(
          outputEngine: output,
          inputEngine: input,
          headless: true,
        );
        addTearDown(matrix.dispose);

        await matrix.setSampleRate(44100);
        matrix.setBufferSize(512);
        matrix.setMasterGain(0.8);

        await matrix.selectInputDevice('mock_scarlett_usb');

        expect(spy.selectedInputs, contains('mock_scarlett_usb'));
        expect(spy.getSelectedInputDevice(), equals('mock_scarlett_usb'));
        expect(matrix.matrix.activeInputDevice.id, equals('mock_scarlett_usb'));
        expect(matrix.matrix.sampleRate, equals(44100));
        expect(matrix.matrix.bufferSize, equals(512));
        expect(matrix.matrix.masterGain, closeTo(0.8, 1e-6));
      },
    );

    test(
      'AudioMatrixHardwareRestore.resolveInputDevices falls back to native capture devices when input engine only exposes default',
      () {
        final spy = _SpyNativeEngine(
          captureDevices: const [
            AudioDeviceEntity(
              id: 'usb_mic_1',
              label: 'USB Condenser Mic',
              direction: AudioDeviceDirection.input,
            ),
          ],
        );

        final resolved = AudioMatrixHardwareRestore.resolveInputDevices([
          AudioDeviceEntity.systemDefault(),
        ], spy);
        expect(resolved.map((d) => d.id), equals(['usb_mic_1']));

        final preserved = AudioMatrixHardwareRestore.resolveInputDevices([
          AudioDeviceEntity.systemDefault(),
          const AudioDeviceEntity(id: 'record_mic', label: 'Record Mic'),
        ], spy);
        expect(preserved.map((d) => d.id), equals(['default', 'record_mic']));
      },
    );
  });
}
