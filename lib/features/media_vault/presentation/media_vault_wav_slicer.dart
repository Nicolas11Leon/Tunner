import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';

/// Performs seek slicing away from the UI isolate.
class MediaVaultWavSlicer {
  const MediaVaultWavSlicer._();

  static Future<({Float32List samples, int sampleRate, Uint8List slicedWav})?>
  decodeAndSlice(Uint8List wavBytes, int fromMs) {
    return Isolate.run(() {
      const codec = CanonicalWavCodec();
      final decoded = codec.tryDecode(wavBytes);
      if (decoded == null || decoded.samples.isEmpty) return null;
      final startSample = math.min(
        decoded.samples.length - 1,
        ((fromMs / 1000.0) * decoded.sampleRate).round().clamp(
          0,
          decoded.samples.length - 1,
        ),
      );
      final samples = Float32List.fromList(decoded.samples);
      final sliced = Float32List.sublistView(samples, startSample);
      return (
        samples: samples,
        sampleRate: decoded.sampleRate,
        slicedWav: codec.encodeMono16Bit(
          sliced,
          sampleRate: decoded.sampleRate,
        ),
      );
    });
  }

  static Future<Uint8List> slice(
    Float32List samples,
    int sampleRate,
    int fromMs,
  ) {
    return Isolate.run(() {
      final startSample = math.min(
        samples.length - 1,
        ((fromMs / 1000.0) * sampleRate).round().clamp(0, samples.length - 1),
      );
      final sliced = Float32List.sublistView(samples, startSample);
      return const CanonicalWavCodec().encodeMono16Bit(
        sliced,
        sampleRate: sampleRate,
      );
    });
  }
}
