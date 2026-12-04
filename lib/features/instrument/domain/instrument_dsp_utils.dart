import 'dart:math' as math;
import 'dart:typed_data';

/// Shared Pure Dart acoustic pitch and PCM16 WAV encoding helpers for all
/// Tunner instrument studio engines.
class InstrumentDspUtils {
  const InstrumentDspUtils._();

  static const List<String> _solfegeNames = [
    'Do',
    'Do#',
    'Re',
    'Re#',
    'Mi',
    'Fa',
    'Fa#',
    'Sol',
    'Sol#',
    'La',
    'La#',
    'Si',
  ];

  /// Equal-temperament MIDI-to-Hz conversion anchored at A4 = 440.0 Hz.
  static double midiToFrequency(int midi) {
    return 440.0 * math.pow(2.0, (midi - 69) / 12.0);
  }

  /// Converts a MIDI note number to Spanish solfege notation (e.g., 60 -> Do4).
  static String midiToNoteName(int midi) {
    final pitchClass = ((midi % 12) + 12) % 12;
    final octave = (midi ~/ 12) - 1;
    return '${_solfegeNames[pitchClass]}$octave';
  }

  /// Normalizes [buffer] in-place so its peak amplitude does not exceed [targetPeak].
  static void normalizePeak(Float32List buffer, {double targetPeak = 0.90}) {
    double maxAbs = 0.0;
    for (int i = 0; i < buffer.length; i++) {
      final v = buffer[i].abs();
      if (v > maxAbs) maxAbs = v;
    }
    if (maxAbs > 1e-9) {
      final gain = targetPeak / maxAbs;
      for (int i = 0; i < buffer.length; i++) {
        buffer[i] = (buffer[i] * gain).clamp(-1.0, 1.0);
      }
    }
  }

  /// Encodes mono `Float32List` PCM samples into a 16-bit PCM RIFF/WAVE buffer.
  static Uint8List encodePcmToWavBytes(
    Float32List pcm, {
    int sampleRate = 44100,
  }) {
    final dataByteCount = pcm.length * 2;
    final totalBytes = 44 + dataByteCount;
    final bytes = ByteData(totalBytes);

    // RIFF header
    bytes.setUint8(0, 0x52); // R
    bytes.setUint8(1, 0x49); // I
    bytes.setUint8(2, 0x46); // F
    bytes.setUint8(3, 0x46); // F
    bytes.setUint32(4, 36 + dataByteCount, Endian.little);
    bytes.setUint8(8, 0x57); // W
    bytes.setUint8(9, 0x41); // A
    bytes.setUint8(10, 0x56); // V
    bytes.setUint8(11, 0x45); // E

    // fmt chunk
    bytes.setUint8(12, 0x66); // f
    bytes.setUint8(13, 0x6D); // m
    bytes.setUint8(14, 0x74); // t
    bytes.setUint8(15, 0x20); // space
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little); // PCM
    bytes.setUint16(22, 1, Endian.little); // Mono
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);

    // data chunk
    bytes.setUint8(36, 0x64); // d
    bytes.setUint8(37, 0x61); // a
    bytes.setUint8(38, 0x74); // t
    bytes.setUint8(39, 0x61); // a
    bytes.setUint32(40, dataByteCount, Endian.little);

    for (int i = 0; i < pcm.length; i++) {
      final clamped = pcm[i].clamp(-1.0, 1.0);
      final int16 = (clamped * 32767.0).round().clamp(-32768, 32767);
      bytes.setInt16(44 + i * 2, int16, Endian.little);
    }

    return bytes.buffer.asUint8List();
  }
}
