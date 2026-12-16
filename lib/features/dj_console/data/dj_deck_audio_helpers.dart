import 'dart:math' as math;
import 'dart:typed_data';

import '../../audio_synthesizer/domain/pcm_wav_synthesizer.dart';

String? inferDjCompressedExtension(
  String? filePath,
  String? title,
  Uint8List? bytes,
) {
  for (final candidate in [filePath, title]) {
    if (candidate != null && candidate.contains('.')) {
      final ext = candidate.split('.').last.trim().toLowerCase();
      if (ext.isNotEmpty && ext != 'wav') return ext;
    }
  }
  if (bytes != null && bytes.length >= 4) {
    if ((bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) ||
        (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0)) {
      return 'mp3';
    }
    if (bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return 'flac';
    }
    if (bytes[0] == 0x4F &&
        bytes[1] == 0x67 &&
        bytes[2] == 0x67 &&
        bytes[3] == 0x53) {
      return 'ogg';
    }
  }
  return null;
}

/// Sintetiza un bucle de demostración con bombo, sub-bajo, hi-hats y lead.
Uint8List generateDjAudibleRhythmWav({
  required double bpm,
  required double bassFreqHz,
  required double durationSeconds,
  required bool accentLead,
}) {
  // 44.1 kHz is the PCM rate consumed by the deck audio pipeline. The kick
  // sweeps 150 Hz toward 40 Hz with exponential envelopes of 30 ms and 70 ms.
  // The sub-bass decays over 120 ms; offbeat hi-hats use a 20 ms envelope.
  // Optional lead notes use a repeating 2:2.4:3:4 frequency ratio and an
  // 80 ms envelope. These values shape only the non-realtime demo buffer.
  const sampleRate = 44100;
  final totalSamples = (sampleRate * durationSeconds).round();
  final pcmBytes = ByteData(totalSamples * 2);
  final beatIntervalSamples = (sampleRate * 60.0 / bpm).round();

  for (int i = 0; i < totalSamples; i++) {
    final t = i / sampleRate;
    final beatPos = i % beatIntervalSamples;
    final beatTime = beatPos / sampleRate;
    final kickEnv = math.exp(-beatTime / 0.07);
    final kickFreq = 40.0 + 110.0 * math.exp(-beatTime / 0.03);
    final kickSignal =
        math.sin(2.0 * math.pi * kickFreq * beatTime) * kickEnv * 0.7;
    final subBassEnv = math.exp(
      -(beatPos % (beatIntervalSamples ~/ 2)) / (sampleRate * 0.12),
    );
    final subBassSignal =
        math.sin(2.0 * math.pi * bassFreqHz * t) * subBassEnv * 0.45;

    double hatSignal = 0.0;
    if (beatPos > beatIntervalSamples ~/ 2) {
      final hatTime = (beatPos - beatIntervalSamples ~/ 2) / sampleRate;
      final hatEnv = math.exp(-hatTime / 0.02);
      final noise = (math.sin(i * 12.9898) * 43758.5453).remainder(1.0);
      hatSignal = noise * hatEnv * (accentLead ? 0.35 : 0.25);
    }

    double synthLead = 0.0;
    if (accentLead) {
      final chordNote = (t * (bpm / 60.0) * 2.0).floor() % 4;
      final noteFreq =
          bassFreqHz *
          (chordNote == 0
              ? 2.0
              : chordNote == 1
              ? 2.4
              : chordNote == 2
              ? 3.0
              : 4.0);
      final leadEnv = math.exp(
        -(beatPos % (beatIntervalSamples ~/ 4)) / (sampleRate * 0.08),
      );
      synthLead = math.sin(2.0 * math.pi * noteFreq * t) * leadEnv * 0.25;
    }

    final mixed = (kickSignal + subBassSignal + hatSignal + synthLead).clamp(
      -1.0,
      1.0,
    );
    pcmBytes.setInt16(
      i * 2,
      (mixed * 32767.0).round().clamp(-32768, 32767),
      Endian.little,
    );
  }

  final header = PcmWavSynthesizer.buildWavHeader(
    pcmDataBytes: pcmBytes.lengthInBytes,
    sampleRate: sampleRate,
    channels: 1,
    bitsPerSample: 16,
  );
  final result = Uint8List(header.length + pcmBytes.lengthInBytes);
  result.setRange(0, header.length, header);
  result.setRange(header.length, result.length, pcmBytes.buffer.asUint8List());
  return result;
}
