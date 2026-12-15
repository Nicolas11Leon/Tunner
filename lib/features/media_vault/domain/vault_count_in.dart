import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../audio_synthesizer/domain/pcm_wav_synthesizer.dart';

/// Prepara un único WAV para que los clics y el acompañamiento compartan reloj.
class VaultCountIn {
  const VaultCountIn._();

  static Future<({Uint8List wav, Duration duration})> prepareAsync({
    required Uint8List backing,
    required double bpm,
    required int numerator,
    required int denominator,
    required int bars,
  }) => Isolate.run(
    () => prepare(
      backing: backing,
      bpm: bpm,
      numerator: numerator,
      denominator: denominator,
      bars: bars,
    ),
  );

  static ({Uint8List wav, Duration duration}) prepare({
    required Uint8List backing,
    required double bpm,
    required int numerator,
    required int denominator,
    required int bars,
  }) {
    if (!bpm.isFinite ||
        bpm < 40 ||
        bpm > 240 ||
        numerator < 1 ||
        numerator > 32 ||
        denominator < 1 ||
        denominator > 32 ||
        (denominator & (denominator - 1)) != 0 ||
        bars < 0 ||
        bars > 2) {
      throw ArgumentError('Tempo, compás o conteo fuera de rango.');
    }
    const header = CanonicalWavCodec.standardHeaderBytes;
    if (backing.length < header) throw const FormatException('WAV incompleto.');
    final data = ByteData.sublistView(backing);
    bool tag(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        if (backing[offset + i] != value.codeUnitAt(i)) return false;
      }
      return true;
    }

    final rate = data.getUint32(24, Endian.little);
    final size = data.getUint32(40, Endian.little);
    if (!tag(0, 'RIFF') ||
        !tag(8, 'WAVE') ||
        !tag(12, 'fmt ') ||
        data.getUint32(16, Endian.little) != 16 ||
        !tag(36, 'data') ||
        data.getUint16(20, Endian.little) != 1 ||
        data.getUint16(22, Endian.little) != 1 ||
        data.getUint16(34, Endian.little) != 16 ||
        rate == 0 ||
        size.isOdd ||
        size != backing.length - header) {
      throw const FormatException('Se requiere WAV PCM16 mono canónico.');
    }
    if (bars == 0) return (wav: backing, duration: Duration.zero);
    // BPM se refiere a negras: cada pulso de la métrica vale 4/denominador.
    final framesPerBeat = rate * 60.0 / bpm * 4 / denominator;
    final prefixFrames = (framesPerBeat * numerator * bars).round();
    final prefixBytes = prefixFrames * 2;
    final wav = Uint8List(header + prefixBytes + size);
    wav.setRange(
      0,
      header,
      CanonicalWavCodec.buildHeader(
        dataBytes: prefixBytes + size,
        sampleRate: rate,
      ),
    );
    final clicks = [
      for (final downbeat in [true, false])
        PcmWavSynthesizer.generateMetronomeClickWav(
          isDownbeat: downbeat,
          sampleRate: rate,
        ),
    ];
    for (var beat = 0; beat < numerator * bars; beat++) {
      final start = (framesPerBeat * beat).round() * 2;
      final end = ((framesPerBeat * (beat + 1)).round() * 2).clamp(
        0,
        prefixBytes,
      );
      final click = clicks[beat % numerator == 0 ? 0 : 1];
      final length = (click.length - header).clamp(0, end - start);
      wav.setRange(header + start, header + start + length, click, header);
    }
    wav.setRange(header + prefixBytes, wav.length, backing, header);
    return (
      wav: wav,
      duration: Duration(microseconds: (prefixFrames * 1000000 / rate).round()),
    );
  }
}
