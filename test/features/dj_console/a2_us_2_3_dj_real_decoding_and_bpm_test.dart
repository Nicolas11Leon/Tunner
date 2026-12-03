import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/dj_console/domain/bpm_beat_tracker_engine.dart';

void main() {
  group('A2-US-2.3 DJ Real Decoding and BPM Tracker Tests', () {
    test('CanonicalWavCodec decodes valid RIFF WAVE buffer correctly', () {
      final sampleRate = 44100;
      final numSamples = 44100; // 1 second
      final dataSize = numSamples * 2;
      final fileSize = 36 + dataSize;

      final wavBytes = Uint8List(8 + fileSize);
      final bd = ByteData.sublistView(wavBytes);

      // RIFF header
      wavBytes.setRange(0, 4, 'RIFF'.codeUnits);
      bd.setUint32(4, fileSize, Endian.little);
      wavBytes.setRange(8, 12, 'WAVE'.codeUnits);

      // fmt sub-chunk
      wavBytes.setRange(12, 16, 'fmt '.codeUnits);
      bd.setUint32(16, 16, Endian.little); // Subchunk1Size (16 for PCM)
      bd.setUint16(20, 1, Endian.little); // AudioFormat (1 for PCM)
      bd.setUint16(22, 1, Endian.little); // NumChannels (1)
      bd.setUint32(24, sampleRate, Endian.little); // SampleRate
      bd.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
      bd.setUint16(32, 2, Endian.little); // BlockAlign
      bd.setUint16(34, 16, Endian.little); // BitsPerSample

      // data sub-chunk
      wavBytes.setRange(36, 40, 'data'.codeUnits);
      bd.setUint32(40, dataSize, Endian.little);

      for (int i = 0; i < numSamples; i++) {
        final sampleVal = (32767 * 0.5).round();
        bd.setInt16(44 + i * 2, sampleVal, Endian.little);
      }

      final decoded = CanonicalWavCodec.decodeMonoFloat32OrEmpty(wavBytes);
      expect(decoded.length, equals(numSamples));
    });

    test('BpmBeatTrackerEngine estimates 128 BPM with error < 0.5 BPM', () {
      final sampleRate = 44100;
      final targetBpm = 128.0;
      final durationSeconds = 6;
      final totalSamples = sampleRate * durationSeconds;
      final samples = Float32List(totalSamples);

      final intervalSamples = (sampleRate * (60.0 / targetBpm)).round();
      for (int i = 0; i < totalSamples; i += intervalSamples) {
        for (int k = 0; k < 120 && (i + k) < totalSamples; k++) {
          samples[i + k] = 1.0 - (k / 120.0);
        }
      }

      final estimated = BpmBeatTrackerEngine.estimateBpm(
        samples: samples,
        sampleRate: sampleRate,
      );

      expect((estimated - targetBpm).abs(), lessThan(0.5));
    });

    test('BpmBeatTrackerEngine corpus 70-180 BPM accuracy', () {
      final testBpms = [75.0, 90.0, 110.0, 120.0, 128.0, 140.0, 170.0];
      final sampleRate = 44100;
      final durationSeconds = 6;
      final totalSamples = sampleRate * durationSeconds;

      for (final targetBpm in testBpms) {
        final samples = Float32List(totalSamples);
        final intervalSamples = (sampleRate * (60.0 / targetBpm)).round();
        for (int i = 0; i < totalSamples; i += intervalSamples) {
          for (int k = 0; k < 100 && (i + k) < totalSamples; k++) {
            samples[i + k] = 0.8;
          }
        }

        final estimated = BpmBeatTrackerEngine.estimateBpm(
          samples: samples,
          sampleRate: sampleRate,
        );

        expect(
          (estimated - targetBpm).abs(),
          lessThan(1.5),
          reason: 'Failed for target BPM $targetBpm, got $estimated',
        );
      }
    });
  });
}
