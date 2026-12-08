import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_device_matrix_service.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_engine.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group(
    'AUDIO-US-3.3 Real Devices, Buffer Size, Sample Rate & FFI Reconfiguration',
    () {
      test(
        'StudioAudioDeviceMatrixService wires bufferSize, sampleRate, output and cue selection',
        () async {
          final outputEngine = MemoryStudioAudioEngine();
          final inputEngine = MemoryStudioAudioInputEngine();
          final matrixService = StudioAudioDeviceMatrixService(
            outputEngine: outputEngine,
            inputEngine: inputEngine,
            headless: true,
          );
          addTearDown(matrixService.dispose);

          expect(matrixService.matrix.bufferSize, equals(256));
          expect(matrixService.matrix.sampleRate, equals(48000));

          matrixService.setBufferSize(512);
          expect(matrixService.matrix.bufferSize, equals(512));

          await matrixService.setSampleRate(44100);
          expect(matrixService.matrix.sampleRate, equals(44100));

          final outputs = matrixService.matrix.availableOutputs;
          expect(outputs, isNotEmpty);

          await matrixService.selectOutputDevice(outputs.first.id);
          expect(
            matrixService.matrix.activeOutputDevice.id,
            equals(outputs.first.id),
          );

          if (outputs.length > 1) {
            await matrixService.selectCueOutputDevice(outputs[1].id);
            expect(
              matrixService.matrix.cueOutputDevice?.id,
              equals(outputs[1].id),
            );
          }
        },
      );

      test(
        'NativeAudioEngineFfi exposes playback device enumeration and stubs when unavailable',
        () {
          final engine = NativeAudioEngineFfi(
            sampleRate: 48000,
            blockSize: 256,
          );
          addTearDown(engine.dispose);

          final devices = engine.listPlaybackDevices();
          expect(devices, isNotEmpty);

          final rc = engine.reconfigure(sampleRate: 44100, blockSize: 128);
          expect(rc, anyOf(equals(0), equals(-1)));

          final rcOut = engine.selectOutputDevice(devices.first.id);
          expect(rcOut, anyOf(equals(0), equals(-1)));

          final rcCue = engine.selectCueOutputDevice(devices.first.id);
          expect(rcCue, anyOf(equals(0), equals(-1)));
        },
      );
    },
  );
}
