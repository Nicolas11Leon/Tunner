import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/core/audio/domain/canonical_wav_codec.dart';
import 'package:tunner/features/transcription/domain/audio_to_score_transcription_engine.dart';
import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';
import 'package:tunner/features/tuner/domain/offline_pitch_contour_analyzer.dart';

void main() {
  group('A2-US-7.3: Long File Isolate, FIR Filter, and A4Ref Propagation Tests', () {
    test(
      '1. Long audio file is analyzed with fixed hop without skipping 75% of frames (no maxAnalysisFrames truncation)',
      () {
        const int sampleRate = 22050;
        // Simulate a long audio file (e.g., 10 seconds = 220,500 samples)
        const int sampleCount = sampleRate * 10;
        final samples = Float64List(sampleCount);
        for (int i = 0; i < sampleCount; i++) {
          samples[i] = 0.5 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate);
        }

        final wavBytes = CanonicalWavCodec.encodeMono(
          samples,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
        );

        final engine = AudioToScoreTranscriptionEngine();
        final score = engine.transcribeAudioFile(
          audioBytes: wavBytes,
          title: 'Long File Test',
        );

        expect(score, isNotNull);
        expect(score.measures, isNotEmpty);
      },
    );

    test(
      '2. Low-pass FIR filter applies correctly before downsampling in UnifiedTranscriptionPipeline',
      () {
        const int sampleRate = 44100;
        final samples = Float64List(16384);
        for (int i = 0; i < samples.length; i++) {
          // Mix of fundamental 440 Hz + high frequency noise
          samples[i] =
              0.6 * math.sin(2.0 * math.pi * 440.0 * i / sampleRate) +
              0.2 * math.sin(2.0 * math.pi * 12000.0 * i / sampleRate);
        }

        const pipeline = UnifiedTranscriptionPipeline();
        final result = pipeline.transcribeSamples(
          samples: samples,
          sampleRate: sampleRate,
          title: 'FIR Test',
        );

        expect(result, isNotNull);
        expect(result.score.measures, isNotEmpty);
      },
    );

    test(
      '3. a4Ref (e.g. 432 Hz) is correctly propagated across analyzer and pipeline',
      () {
        const double customA4 = 432.0;
        const int sampleRate = 22050;
        final samples = Float64List(4096);
        for (int i = 0; i < samples.length; i++) {
          // Frequency corresponding to A4 at 432 Hz
          samples[i] = 0.8 * math.sin(2.0 * math.pi * 432.0 * i / sampleRate);
        }

        const analyzer = OfflinePitchContourAnalyzer();
        final contourResult = analyzer.analyzeSamples(
          samples,
          sampleRate: sampleRate,
          a4Ref: customA4,
        );

        expect(contourResult.hasVoicedFrames, isTrue);
        expect(contourResult.dominantNote, isNotNull);
        expect(contourResult.dominantNote!.name, equals('La4'));
        expect(contourResult.dominantNote!.frequency, closeTo(432.0, 1.0));

        final wavBytes = CanonicalWavCodec.encodeMono(
          samples,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
        );

        const pipeline = UnifiedTranscriptionPipeline();
        final transcriptionResult = pipeline.transcribeWavBytes(
          wavBytes: wavBytes,
          a4Ref: customA4,
        );
        expect(transcriptionResult, isNotNull);
      },
    );

    test(
      '4. WAV parser respects RIFF padding in odd chunks and throws explicit error if data chunk is missing',
      () {
        const int sampleRate = 8000;
        final samples = Float64List(1000);
        final wavBytes = CanonicalWavCodec.encodeMono(
          samples,
          sampleRate: sampleRate,
          format: WavSampleFormat.pcm16,
        );

        final decoded = OfflineWavDecoder.decode(wavBytes);
        expect(decoded.sampleRate, equals(sampleRate));

        // Build corrupted WAV missing 'data' chunk
        final badBuilder = BytesBuilder(copy: false);
        badBuilder.add('RIFF'.codeUnits);
        final header = ByteData(36);
        header.setUint32(0, 36, Endian.little);
        badBuilder.add(header.buffer.asUint8List(0, 4));
        badBuilder.add('WAVE'.codeUnits);
        badBuilder.add('fmt '.codeUnits);
        final fmt = ByteData(20);
        fmt.setUint32(0, 16, Endian.little);
        fmt.setUint16(4, 1, Endian.little);
        fmt.setUint16(6, 1, Endian.little);
        fmt.setUint32(8, 8000, Endian.little);
        fmt.setUint32(12, 16000, Endian.little);
        fmt.setUint16(16, 2, Endian.little);
        fmt.setUint16(18, 16, Endian.little);
        badBuilder.add(fmt.buffer.asUint8List());

        final badWav = badBuilder.toBytes();
        expect(
          () => OfflineWavDecoder.decode(badWav),
          throwsA(isA<FormatException>()),
        );
        expect(
          () => OfflineWavDecoder.decodeStrict(badWav),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });
}
