import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/audio_pcm_frame.dart';
import 'package:tunner/core/audio/infrastructure/memory_studio_audio_input_engine.dart';
import 'package:tunner/core/audio/infrastructure/studio_audio_input_engine.dart';
import 'package:tunner/features/tuner/data/pitch_detector_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioPcmFrame Tests', () {
    test('Constructs normalized float samples from PCM 16-bit bytes', () {
      final byteData = ByteData(4);
      byteData.setInt16(0, 16384, Endian.little); // 16384 / 32768 = 0.5
      byteData.setInt16(2, -32768, Endian.little); // -32768 / 32768 = -1.0

      final frame = AudioPcmFrame.fromPcm16Bytes(
        bytes: byteData.buffer.asUint8List(),
        sampleRate: 44100,
      );

      expect(frame.samples.length, 2);
      expect(frame.samples[0], closeTo(0.5, 1e-4));
      expect(frame.samples[1], closeTo(-1.0, 1e-4));
      expect(frame.peakDb, greaterThan(-1.0));
      expect(frame.rmsDb, greaterThan(-10.0));
    });

    test('Silence frame produces -100 dBFS floor', () {
      final frame = AudioPcmFrame.silence(numSamples: 512);
      expect(frame.samples.length, 512);
      expect(frame.rmsDb, -100.0);
      expect(frame.peakDb, -100.0);
    });
  });

  group('StudioAudioInputEngine Tests', () {
    late MemoryStudioAudioInputEngine inputEngine;

    setUp(() {
      inputEngine = MemoryStudioAudioInputEngine();
    });

    tearDown(() {
      inputEngine.dispose();
    });

    test(
      'listInputDevices enumerates physical and virtual interfaces',
      () async {
        final devices = await inputEngine.listInputDevices();
        expect(devices.isNotEmpty, isTrue);
        expect(devices.any((d) => d.id == 'default'), isTrue);
      },
    );

    test('setInputDevice updates active device model', () async {
      await inputEngine.setInputDevice('mock_scarlett_usb');
      expect(inputEngine.currentDevice?.id, 'mock_scarlett_usb');
      expect(inputEngine.currentDevice?.label, contains('Focusrite Scarlett'));
    });

    test('startCapture and stopCapture cycle', () async {
      expect(inputEngine.isCapturing, isFalse);

      await inputEngine.startCapture(sampleRate: 44100, bufferSize: 512);
      expect(inputEngine.isCapturing, isTrue);

      await inputEngine.stopCapture();
      expect(inputEngine.isCapturing, isFalse);
    });

    test('emits AudioPcmFrame with real-time dBFS telemetry', () async {
      AudioPcmFrame? receivedFrame;
      double? receivedRms;

      final sub1 = inputEngine.pcmFrameStream.listen((f) => receivedFrame = f);
      final sub2 = inputEngine.rmsDbStream.listen((rms) => receivedRms = rms);

      final testFrame = AudioPcmFrame.fromPcm16Bytes(
        bytes: Uint8List.fromList([0x00, 0x40, 0x00, 0xC0]), // 0.5, -0.5
      );

      inputEngine.emitMockFrame(testFrame);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(receivedFrame, isNotNull);
      expect(receivedFrame!.samples.length, 2);
      expect(receivedRms, isNotNull);
      expect(receivedRms!, greaterThan(-15.0));

      await sub1.cancel();
      await sub2.cancel();
    });

    test(
      'independent output listeners receive only their selected streams',
      () async {
        double? receivedPeak;
        final peakSub = inputEngine.peakDbStream.listen((peak) {
          receivedPeak = peak;
        });

        inputEngine.emitMockFrame(AudioPcmFrame.silence(numSamples: 64));
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(receivedPeak, -100.0);
        await peakSub.cancel();
      },
    );
  });

  group('PitchDetectorService Core Input Integration Tests', () {
    test(
      'PitchDetectorService lists devices via Core Audio Input Engine',
      () async {
        final memoryEngine = MemoryStudioAudioInputEngine();
        final pitchService = PitchDetectorService(inputEngine: memoryEngine);

        final devices = await pitchService.listInputDevices();
        expect(devices.isNotEmpty, isTrue);
        expect(
          devices.any(
            (d) => d.contains('Focusrite') || d.contains('Predeterminado'),
          ),
          isTrue,
        );
      },
    );

    test('StudioAudioInputEngine.normalizeDeviceId strips surrounding quotes', () {
      expect(
        StudioAudioInputEngine.normalizeDeviceId(
          '"alsa_input.pci-0000_00_1f.3.analog-stereo"',
        ),
        'alsa_input.pci-0000_00_1f.3.analog-stereo',
      );
      expect(
        StudioAudioInputEngine.normalizeDeviceId('  "mic_usb"  '),
        'mic_usb',
      );
      expect(StudioAudioInputEngine.normalizeDeviceId('default'), 'default');
    });
  });
}
