import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/transcription/domain/audio_to_score_transcription_engine.dart';

Uint8List _generateWavPcm16({
  required List<({double freqHz, double durationSec})> tones,
  int sampleRate = 44100,
}) {
  final totalSamples = tones.fold<int>(
    0,
    (sum, t) => sum + (t.durationSec * sampleRate).round(),
  );
  final dataSize = totalSamples * 2; // 16-bit mono = 2 bytes per sample
  final totalFileSize = 36 + dataSize;

  final bytes = Uint8List(44 + dataSize);
  final byteData = ByteData.sublistView(bytes);

  // RIFF header
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  byteData.setUint32(4, totalFileSize, Endian.little);
  bytes.setRange(8, 12, 'WAVE'.codeUnits);

  // fmt chunk
  bytes.setRange(12, 16, 'fmt '.codeUnits);
  byteData.setUint32(16, 16, Endian.little); // chunk size 16
  byteData.setUint16(20, 1, Endian.little); // PCM format 1
  byteData.setUint16(22, 1, Endian.little); // 1 channel (mono)
  byteData.setUint32(24, sampleRate, Endian.little);
  byteData.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  byteData.setUint16(32, 2, Endian.little); // block align
  byteData.setUint16(34, 16, Endian.little); // bits per sample

  // data chunk
  bytes.setRange(36, 40, 'data'.codeUnits);
  byteData.setUint32(40, dataSize, Endian.little);

  int sampleOffset = 0;
  for (final tone in tones) {
    final toneSamples = (tone.durationSec * sampleRate).round();
    final angularFreq = 2.0 * math.pi * tone.freqHz / sampleRate;

    for (int i = 0; i < toneSamples; i++) {
      final sampleFloat = (tone.freqHz > 0)
          ? math.sin(angularFreq * i) * 0.75
          : 0.0;
      final sampleInt16 = (sampleFloat * 32767).clamp(-32768, 32767).toInt();
      byteData.setInt16(
        44 + (sampleOffset + i) * 2,
        sampleInt16,
        Endian.little,
      );
    }
    sampleOffset += toneSamples;
  }

  return bytes;
}

Uint8List _generateWavWithSampleFormat({
  required int bitsPerSample,
  required int audioFormat,
  int channels = 1,
  int sampleRate = 8000,
}) {
  const durationSeconds = 0.25;
  final frameCount = (durationSeconds * sampleRate).round();
  final bytesPerSample = bitsPerSample ~/ 8;
  final dataSize = frameCount * channels * bytesPerSample;
  final bytes = Uint8List(44 + dataSize);
  final data = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  data.setUint32(4, 36 + dataSize, Endian.little);
  bytes.setRange(8, 12, 'WAVE'.codeUnits);
  bytes.setRange(12, 16, 'fmt '.codeUnits);
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, audioFormat, Endian.little);
  data.setUint16(22, channels, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * channels * bytesPerSample, Endian.little);
  data.setUint16(32, channels * bytesPerSample, Endian.little);
  data.setUint16(34, bitsPerSample, Endian.little);
  bytes.setRange(36, 40, 'data'.codeUnits);
  data.setUint32(40, dataSize, Endian.little);

  for (var frame = 0; frame < frameCount; frame++) {
    final sample = math.sin(2 * math.pi * 440 * frame / sampleRate) * 0.6;
    for (var channel = 0; channel < channels; channel++) {
      final offset = 44 + (frame * channels + channel) * bytesPerSample;
      switch (bitsPerSample) {
        case 8:
          bytes[offset] = (sample * 127 + 128).round().clamp(0, 255);
        case 16:
          data.setInt16(offset, (sample * 32767).round(), Endian.little);
        case 24:
          final value = (sample * 8388607).round();
          bytes[offset] = value & 0xff;
          bytes[offset + 1] = (value >> 8) & 0xff;
          bytes[offset + 2] = (value >> 16) & 0xff;
        case 32:
          if (audioFormat == 3) {
            data.setFloat32(offset, sample, Endian.little);
          } else {
            data.setInt32(offset, (sample * 2147483647).round(), Endian.little);
          }
        case 64:
          if (audioFormat == 3) {
            data.setFloat64(offset, sample, Endian.little);
          } else {
            data.setInt64(
              offset,
              (sample * 9223372036854775807).round(),
              Endian.little,
            );
          }
      }
    }
  }
  return bytes;
}

void main() {
  group('AudioToScoreTranscriptionEngine Tests', () {
    const engine = AudioToScoreTranscriptionEngine(
      windowSize: 2048,
      hopSize: 512,
      minClarity: 0.60,
      silenceRms: 0.005,
    );

    test(
      'Transcribes pure A4 (440 Hz) and C5 (523.25 Hz) tones into structured score',
      () {
        // 0.6 seconds of A4 (440 Hz), then 0.6 seconds of C5 (523.25 Hz) at 120 BPM
        final wavData = _generateWavPcm16(
          tones: [
            (freqHz: 440.0, durationSec: 0.6),
            (freqHz: 523.25, durationSec: 0.6),
          ],
        );

        final score = engine.transcribeAudioFile(
          audioBytes: wavData,
          title: 'Grabación de Estudio',
          bpm: 120,
        );

        expect(score.title, equals('Grabación de Estudio'));
        expect(score.measures, isNotEmpty);

        // Verify that pitched notes were detected
        final allNotes = score.measures.expand((m) => m.notes).toList();
        final pitchedNotes = allNotes.where((n) => !n.isRest).toList();

        expect(pitchedNotes.length, greaterThanOrEqualTo(2));
        // First detected pitch should be La4 (A4)
        expect(pitchedNotes.first.noteName, contains('La4'));
        // Second distinct pitch should be Do5 (C5)
        expect(pitchedNotes.any((n) => n.noteName.contains('Do5')), isTrue);
      },
    );

    test('Empty audio buffer returns single empty measure', () {
      final score = engine.transcribeAudioFile(
        audioBytes: Uint8List(0),
        title: 'Vacio',
      );

      expect(score.measures.length, equals(1));
      expect(score.measures.first.notes.every((n) => n.isRest), isTrue);
    });

    test('Complete silence generates rest notes', () {
      final wavData = _generateWavPcm16(
        tones: [(freqHz: 0.0, durationSec: 0.5)],
      );

      final score = engine.transcribeAudioFile(
        audioBytes: wavData,
        title: 'Silencio',
      );

      expect(score.measures, isNotEmpty);
      final allNotes = score.measures.expand((m) => m.notes).toList();
      // Should only contain rests or be empty
      expect(allNotes.every((n) => n.isRest), isTrue);
    });

    test(
      'Decodes integer PCM 8, 24, 32 and 64 bit plus interleaved stereo',
      () {
        const formats = <({int bits, int encoding, int channels})>[
          (bits: 8, encoding: 1, channels: 1),
          (bits: 16, encoding: 1, channels: 2),
          (bits: 24, encoding: 1, channels: 1),
          (bits: 32, encoding: 1, channels: 1),
          (bits: 64, encoding: 1, channels: 1),
        ];
        const formatEngine = AudioToScoreTranscriptionEngine(
          windowSize: 512,
          hopSize: 128,
        );

        for (final format in formats) {
          final score = formatEngine.transcribeAudioFile(
            audioBytes: _generateWavWithSampleFormat(
              bitsPerSample: format.bits,
              audioFormat: format.encoding,
              channels: format.channels,
            ),
            title: 'PCM ${format.bits}-bit',
          );
          expect(score.title, 'PCM ${format.bits}-bit');
          expect(score.measures, isNotEmpty);
        }
      },
    );

    test('falls back to RMS-weighted ZCR when MPM rejects active audio', () {
      final fallbackEngine = AudioToScoreTranscriptionEngine(
        windowSize: 512,
        hopSize: 128,
        minClarity: 1.01,
      );
      final score = fallbackEngine.transcribeAudioFile(
        audioBytes: _generateWavPcm16(
          tones: [(freqHz: 440.0, durationSec: 0.8)],
          sampleRate: 8000,
        ),
        title: 'Fallback ZCR',
      );
      final notes = score.measures
          .expand((measure) => measure.notes)
          .where((note) => !note.isRest)
          .toList();

      expect(notes, isNotEmpty);
      expect(notes.first.noteName, contains('La4'));
    });

    test('Decodes IEEE float WAV at 32 and 64 bit and bounds samples', () {
      const formatEngine = AudioToScoreTranscriptionEngine(
        windowSize: 512,
        hopSize: 128,
      );
      for (final bits in [32, 64]) {
        final score = formatEngine.transcribeAudioFile(
          audioBytes: _generateWavWithSampleFormat(
            bitsPerSample: bits,
            audioFormat: 3,
            channels: 2,
          ),
          title: 'Float $bits-bit',
        );
        expect(score.title, 'Float $bits-bit');
        expect(score.measures, isNotEmpty);
      }
    });
  });
}
