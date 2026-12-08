import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart';

void main() {
  group('AUDIO-US-2.1 Native miniaudio Decoder FFI Tests', () {
    test(
      'NativeAudioEngineFfi handles missing native library gracefully or initializes successfully',
      () {
        final engine = NativeAudioEngineFfi(sampleRate: 48000, blockSize: 128);
        // Even if native library is absent in VM tests, methods should not crash and return safe defaults / null
        expect(engine.sampleRate, equals(48000));
        expect(engine.blockSize, equals(128));

        // Test decoding empty or invalid memory returns null gracefully
        final emptyResult = engine.decodeAudioMemory(Uint8List(0));
        expect(emptyResult, isNull);

        final invalidResult = engine.decodeAudioFile(
          'non_existent_audio_file_12345.wav',
        );
        expect(invalidResult, isNull);

        engine.dispose();
        expect(engine.isNativeAvailable, isFalse);
      },
    );

    test(
      'DecodedAudioResult structure holds stereo float32 channels and sample rate',
      () {
        final left = Float32List.fromList([0.1, 0.2, 0.3]);
        final right = Float32List.fromList([-0.1, -0.2, -0.3]);
        final result = DecodedAudioResult(
          left: left,
          right: right,
          sampleRate: 48000,
          channels: 2,
        );

        expect(result.frameCount, equals(3));
        expect(result.sampleRate, equals(48000));
        expect(result.channels, equals(2));
        expect(result.left[0], closeTo(0.1, 1e-5));
        expect(result.right[0], closeTo(-0.1, 1e-5));
      },
    );
  });
}
