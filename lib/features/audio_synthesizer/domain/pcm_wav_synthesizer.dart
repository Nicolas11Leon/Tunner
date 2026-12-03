import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';

/// Generador matemático de audio digital en formato canónico RIFF/WAVE PCM.
/// Puro Dart: 100% libre de dependencias de Flutter o plugins de plataforma.
class PcmWavSynthesizer {
  const PcmWavSynthesizer();

  static const int defaultSampleRate = 44100;

  /// Construye la cabecera canónica RIFF/WAVE de 44 bytes delegando en [CanonicalWavCodec].
  static Uint8List buildWavHeader({
    required int pcmDataBytes,
    int sampleRate = defaultSampleRate,
    int channels = 1,
    int bitsPerSample = 16,
  }) {
    return CanonicalWavCodec.buildHeader(
      dataBytes: pcmDataBytes,
      sampleRate: sampleRate,
      channels: channels,
      bitsPerSample: bitsPerSample,
      audioFormat: 1,
    );
  }

  /// Sintetiza un clic percusivo de metrónomo tipo bloque de madera (Woodblock) atonal.
  ///
  /// Emplea un barrido exponencial descendente de frecuencia (FM Chirp) combinado
  /// con componentes inarmónicos de proporción áurea y decaimiento ultrarrápido.
  /// Esta estructura física dispersa la función de correlación (NSDF) a claridad cero,
  /// garantizando que detectores de tono basados en autocorrelación (MPM / YIN)
  /// rechacen el clic como percusión no tonal (`pitched = false`).
  ///
  /// * [isDownbeat]: Si es true, genera el pulso 1 acentuado (3800 Hz inicial, 25 ms).
  /// * Si es false, genera los pulsos secundarios (2800 Hz inicial, 18 ms).
  static Uint8List generateMetronomeClickWav({
    required bool isDownbeat,
    int sampleRate = defaultSampleRate,
  }) {
    final double durationMs = isDownbeat ? 25.0 : 18.0;
    final int totalSamples = (sampleRate * (durationMs / 1000.0)).round();
    final pcmBytes = ByteData(totalSamples * 2);

    final double fStart = isDownbeat ? 3800.0 : 2800.0;
    final double tauChirp = isDownbeat ? 0.0012 : 0.0010;
    final double tauDecay = isDownbeat ? 0.0015 : 0.0012;

    for (int i = 0; i < totalSamples; i++) {
      final double t = i / sampleRate;
      final double env = math.exp(-t / tauDecay);
      final double phase =
          2.0 * math.pi * fStart * tauChirp * (1.0 - math.exp(-t / tauChirp));

      // Combinación de dos componentes inarmónicos (razón áurea 1.618 y número e 2.718)
      // para anular cualquier periodicidad armónica constante en la ventana de autocorrelación
      final double s1 = math.sin(phase);
      final double s2 = math.sin(phase * 1.618);
      final double s3 = math.sin(phase * 2.718);
      final double signal = (s1 + 0.6 * s2 + 0.4 * s3) / 2.0;

      final double sampleValue = 28000.0 * env * signal;
      final int sampleClamped = sampleValue.clamp(-32768.0, 32767.0).round();
      pcmBytes.setInt16(i * 2, sampleClamped, Endian.little);
    }

    final header = buildWavHeader(
      pcmDataBytes: pcmBytes.lengthInBytes,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );

    final wavBuffer = BytesBuilder(copy: false);
    wavBuffer.add(header);
    wavBuffer.add(pcmBytes.buffer.asUint8List());
    return wavBuffer.toBytes();
  }

  /// Sintetiza una onda senoidal pura para el diapasón de concierto con envolvente suave ADSR o bucle sin clics.
  ///
  /// * [frequency]: Frecuencia exacta en hercios (ej. 440.0, 442.0, 432.0, 415.0).
  /// * [durationSeconds]: Duración aproximada del tono continuo (por defecto 1.5 s).
  /// * [seamlessLoop]: Cuando es true, ajusta el búfer a un número entero exacto de ciclos (M)
  ///   con cruce por cero en ambos extremos (fase 0 y fase 2*pi*M) para reproducción continua sin clics ni caídas.
  static Uint8List generateSineToneWav({
    required double frequency,
    double durationSeconds = 1.5,
    int sampleRate = defaultSampleRate,
    bool seamlessLoop = true,
  }) {
    final safeFreq = frequency > 0 ? frequency : 440.0;
    int totalSamples;

    if (seamlessLoop) {
      final cycles = math.max(1, (safeFreq * durationSeconds).round());
      totalSamples = (cycles * sampleRate / safeFreq).round();
    } else {
      totalSamples = (sampleRate * durationSeconds).round();
    }

    final pcmBytes = ByteData(totalSamples * 2);
    const double maxAmplitude = 24000.0; // Amplitud confortable sin distorsión

    final int attackSamples = (sampleRate * 0.015).round();
    final int releaseSamples = (sampleRate * 0.020).round();
    final int releaseStartIndex = totalSamples - releaseSamples;

    for (int i = 0; i < totalSamples; i++) {
      final double t = i / sampleRate;

      double envelope = 1.0;
      if (!seamlessLoop) {
        if (i < attackSamples) {
          envelope = i / attackSamples;
        } else if (i >= releaseStartIndex) {
          envelope = (totalSamples - i) / releaseSamples;
        }
      }

      final double sampleValue =
          maxAmplitude * envelope * math.sin(2.0 * math.pi * safeFreq * t);
      final int sampleClamped = sampleValue.clamp(-32768.0, 32767.0).round();
      pcmBytes.setInt16(i * 2, sampleClamped, Endian.little);
    }

    final header = buildWavHeader(
      pcmDataBytes: pcmBytes.lengthInBytes,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );

    final wavBuffer = BytesBuilder(copy: false);
    wavBuffer.add(header);
    wavBuffer.add(pcmBytes.buffer.asUint8List());
    return wavBuffer.toBytes();
  }

  /// Sintetiza una nota musical acústica melódica con armónicos y envolvente ADSR completa.
  ///
  /// * [frequency]: Frecuencia fundamental $f_0$ en Hz.
  /// * [durationMs]: Duración de la nota en milisegundos.
  /// * [sampleRate]: Tasa de muestreo (por defecto 44100 Hz).
  static Uint8List generateMusicalNoteWav({
    required double frequency,
    required int durationMs,
    int sampleRate = defaultSampleRate,
  }) {
    final int safeDurationMs = math.max(20, durationMs);
    final int totalSamples = (sampleRate * (safeDurationMs / 1000.0)).round();
    final pcmBytes = ByteData(totalSamples * 2);

    const double maxAmplitude = 26000.0;

    // Etapas ADSR adaptativas según la duración
    final double attackSeconds = math.min(0.015, safeDurationMs * 0.00015);
    final double decaySeconds = math.min(0.035, safeDurationMs * 0.00020);
    final double releaseSeconds = math.min(0.025, safeDurationMs * 0.00020);
    const double sustainLevel = 0.85;

    final int attackSamples = (sampleRate * attackSeconds).round();
    final int decaySamples = (sampleRate * decaySeconds).round();
    final int releaseSamples = (sampleRate * releaseSeconds).round();
    final int releaseStartIndex = math.max(0, totalSamples - releaseSamples);

    for (int i = 0; i < totalSamples; i++) {
      final double t = i / sampleRate;

      // Cálculo de envolvente ADSR
      double envelope = sustainLevel;
      if (i < attackSamples && attackSamples > 0) {
        envelope = i / attackSamples; // Ataque lineal 0 -> 1.0
      } else if (i < attackSamples + decaySamples && decaySamples > 0) {
        final double progress = (i - attackSamples) / decaySamples;
        envelope =
            1.0 -
            (1.0 - sustainLevel) * progress; // Decaimiento 1.0 -> sustainLevel
      } else if (i >= releaseStartIndex && releaseSamples > 0) {
        final double progress = (i - releaseStartIndex) / releaseSamples;
        envelope =
            sustainLevel * (1.0 - progress); // Relajación sustainLevel -> 0
      }

      // Síntesis armónica aditiva: 72% fundamental, 20% 2do armónico, 8% 3er armónico
      final double signal =
          0.72 * math.sin(2.0 * math.pi * frequency * t) +
          0.20 * math.sin(4.0 * math.pi * frequency * t) +
          0.08 * math.sin(6.0 * math.pi * frequency * t);

      final double sampleValue = maxAmplitude * envelope * signal;
      final int sampleClamped = sampleValue.clamp(-32768.0, 32767.0).round();
      pcmBytes.setInt16(i * 2, sampleClamped, Endian.little);
    }

    final header = buildWavHeader(
      pcmDataBytes: pcmBytes.lengthInBytes,
      sampleRate: sampleRate,
      channels: 1,
      bitsPerSample: 16,
    );

    final wavBuffer = BytesBuilder(copy: false);
    wavBuffer.add(header);
    wavBuffer.add(pcmBytes.buffer.asUint8List());
    return wavBuffer.toBytes();
  }
}
