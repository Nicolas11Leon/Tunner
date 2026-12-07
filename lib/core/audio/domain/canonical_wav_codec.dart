import 'dart:math' as math;
import 'dart:typed_data';

import 'offline_wav_decoder.dart';

export 'offline_wav_decoder.dart' show DecodedWavAudio, OfflineWavDecoder;

/// Formatos de muestra soportados por el codec WAV canonico de Tunner.
enum WavSampleFormat {
  /// PCM entero lineal con signo de 16 bits (cuantizacion con dither TPDF).
  pcm16,

  /// PCM entero lineal con signo de 24 bits (cuantizacion con dither TPDF).
  pcm24,

  /// Punto flotante IEEE 754 de 32 bits (sin cuantizacion entera ni dither).
  ieeeFloat32;

  /// Profundidad en bits por muestra (16, 24 o 32).
  int get bitsPerSample {
    switch (this) {
      case WavSampleFormat.pcm16:
        return 16;
      case WavSampleFormat.pcm24:
        return 24;
      case WavSampleFormat.ieeeFloat32:
        return 32;
    }
  }

  /// Codigo de formato RIFF/WAVE (`1` = PCM entero, `3` = IEEE Float).
  int get audioFormat {
    switch (this) {
      case WavSampleFormat.pcm16:
      case WavSampleFormat.pcm24:
        return OfflineWavDecoder.formatPcm;
      case WavSampleFormat.ieeeFloat32:
        return OfflineWavDecoder.formatIeeeFloat;
    }
  }

  /// Etiqueta tecnica legible del formato.
  String get label {
    switch (this) {
      case WavSampleFormat.pcm16:
        return '16-bit PCM';
      case WavSampleFormat.pcm24:
        return '24-bit PCM';
      case WavSampleFormat.ieeeFloat32:
        return '32-bit IEEE Float';
    }
  }

  /// Parsea un identificador textual de formato (`pcm16`, `pcm24`, `ieeeFloat32`, `float32`).
  static WavSampleFormat parse(
    String? raw, {
    WavSampleFormat fallback = WavSampleFormat.pcm16,
  }) {
    if (raw == null) return fallback;
    switch (raw.trim().toLowerCase()) {
      case 'pcm16':
      case '16':
      case 'int16':
        return WavSampleFormat.pcm16;
      case 'pcm24':
      case '24':
      case 'int24':
        return WavSampleFormat.pcm24;
      case 'ieeefloat32':
      case 'float32':
      case 'f32':
      case '32':
        return WavSampleFormat.ieeeFloat32;
      default:
        return fallback;
    }
  }
}

/// Codec RIFF/WAVE canonico y unificado de Tunner en Pure Dart.
///
/// Centraliza la construccion de cabeceras RIFF/WAVE, codificacion en 16-bit PCM,
/// 24-bit PCM (con dither TPDF en cuantizacion entera) y 32-bit IEEE float, asi
/// como la decodificacion estricta delegada a [OfflineWavDecoder].
class CanonicalWavCodec {
  /// Tamano estandar de la cabecera RIFF/WAVE canonica (44 bytes).
  static const int standardHeaderBytes = 44;

  /// Semilla determinista por defecto para el generador PRNG del dither TPDF.
  static const int defaultDitherSeed = 0x54554E4E;

  /// Amplitud maxima positiva representable en PCM entero con signo de 16 bits (`2^15 - 1`).
  static const double int16MaxAmplitude = 32767.0;

  /// Amplitud maxima positiva representable en PCM entero con signo de 24 bits (`2^23 - 1`).
  static const double int24MaxAmplitude = 8388607.0;

  const CanonicalWavCodec();

  /// Genera una muestra de dither TPDF en unidades de 1 LSB (`[-1.0, +1.0]`).
  ///
  /// La diferencia de dos variables uniformes independientes $U_1, U_2 \sim \mathcal{U}[0, 1)$
  /// produce una densidad triangular exacta $p(d) = 1 - |d|$ con media cero y
  /// varianza $1/6\text{ LSB}^2$, desacoplando los dos primeros momentos del error
  /// de cuantizacion respecto a la senal (Lipshitz, Wannamaker y Vanderkooy, 1992).
  static double nextTpdfDitherLsb(math.Random rng) =>
      rng.nextDouble() - rng.nextDouble();

  /// Limitador suave analogico mediante tangente hiperbolica.
  static double softLimitTanh(double x) {
    if (!x.isFinite) return 0.0;
    if (x > 20.0) return 1.0;
    if (x < -20.0) return -1.0;
    final double e2x = math.exp(2.0 * x);
    return (e2x - 1.0) / (e2x + 1.0);
  }

  /// Construye una cabecera canonica RIFF/WAVE de 44 bytes.
  static Uint8List buildHeader({
    required int dataBytes,
    int sampleRate = 44100,
    int channels = 1,
    WavSampleFormat format = WavSampleFormat.pcm16,
    int? bitsPerSample,
    int? audioFormat,
  }) {
    final resolvedBits = bitsPerSample ?? format.bitsPerSample;
    final resolvedFormat = audioFormat ?? format.audioFormat;
    final bytesPerSample = resolvedBits ~/ 8;
    final blockAlign = channels * bytesPerSample;
    final byteRate = sampleRate * blockAlign;
    final totalFileSize = 36 + dataBytes;

    final header = ByteData(standardHeaderBytes);

    // 0..3: "RIFF"
    header.setUint8(0, 0x52);
    header.setUint8(1, 0x49);
    header.setUint8(2, 0x46);
    header.setUint8(3, 0x46);

    // 4..7: ChunkSize (tamano total menos 8 bytes)
    header.setUint32(4, totalFileSize, Endian.little);

    // 8..11: "WAVE"
    header.setUint8(8, 0x57);
    header.setUint8(9, 0x41);
    header.setUint8(10, 0x56);
    header.setUint8(11, 0x45);

    // 12..15: "fmt "
    header.setUint8(12, 0x66);
    header.setUint8(13, 0x6D);
    header.setUint8(14, 0x74);
    header.setUint8(15, 0x20);

    // 16..19: Subchunk1Size (16 bytes estandar)
    header.setUint32(16, 16, Endian.little);

    // 20..21: AudioFormat (1 = PCM entero, 3 = IEEE Float)
    header.setUint16(20, resolvedFormat, Endian.little);

    // 22..23: NumChannels
    header.setUint16(22, channels, Endian.little);

    // 24..27: SampleRate
    header.setUint32(24, sampleRate, Endian.little);

    // 28..31: ByteRate
    header.setUint32(28, byteRate, Endian.little);

    // 32..33: BlockAlign
    header.setUint16(32, blockAlign, Endian.little);

    // 34..35: BitsPerSample
    header.setUint16(34, resolvedBits, Endian.little);

    // 36..39: "data"
    header.setUint8(36, 0x64);
    header.setUint8(37, 0x61);
    header.setUint8(38, 0x74);
    header.setUint8(39, 0x61);

    // 40..43: Subchunk2Size (tamano del bloque de muestras en bytes)
    header.setUint32(40, dataBytes, Endian.little);

    return header.buffer.asUint8List();
  }

  /// Codifica canales planares arbitrarios en formato RIFF/WAVE canonico.
  ///
  /// Por defecto espera muestras normalizadas en `[-1.0, 1.0]` (`inputScale = 1.0`).
  /// Cuando [format] es `pcm16` o `pcm24` y [enableTpdfDither] es verdadero, aplica
  /// dither TPDF antes del redondeo entero. En `ieeeFloat32` no se aplica dither.
  static Uint8List encodeChannels({
    required List<List<double>> channels,
    int sampleRate = 44100,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
    int ditherSeed = defaultDitherSeed,
    bool applySoftLimiter = false,
    double inputScale = 1.0,
  }) {
    if (channels.isEmpty) {
      throw ArgumentError('channels must not be empty.');
    }
    if (sampleRate <= 0) {
      throw RangeError.value(sampleRate, 'sampleRate', 'Must be > 0.');
    }

    int frameCount = channels.first.length;
    for (int ch = 1; ch < channels.length; ch++) {
      if (channels[ch].length < frameCount) {
        frameCount = channels[ch].length;
      }
    }

    final int numChannels = channels.length;
    final int bytesPerSample = format.bitsPerSample ~/ 8;
    final int dataBytes = frameCount * numChannels * bytesPerSample;
    final Uint8List out = Uint8List(standardHeaderBytes + dataBytes);

    final Uint8List header = buildHeader(
      dataBytes: dataBytes,
      sampleRate: sampleRate,
      channels: numChannels,
      format: format,
    );
    out.setRange(0, standardHeaderBytes, header);

    final ByteData view = ByteData.sublistView(out);
    final double invScale = (inputScale != 0.0 && inputScale.isFinite)
        ? (1.0 / inputScale)
        : 1.0;
    final math.Random? rng =
        (enableTpdfDither && format != WavSampleFormat.ieeeFloat32)
        ? math.Random(ditherSeed)
        : null;

    int byteOffset = standardHeaderBytes;
    for (int frame = 0; frame < frameCount; frame++) {
      for (int ch = 0; ch < numChannels; ch++) {
        double v = channels[ch][frame];
        if (!v.isFinite) {
          v = 0.0;
        } else {
          v *= invScale;
        }
        if (applySoftLimiter) {
          v = softLimitTanh(v);
        }

        switch (format) {
          case WavSampleFormat.pcm16:
            final clamped = v.clamp(-1.0, 1.0);
            final dither = rng != null ? nextTpdfDitherLsb(rng) : 0.0;
            final q = (clamped * int16MaxAmplitude + dither).round().clamp(
              -32768,
              32767,
            );
            view.setInt16(byteOffset, q, Endian.little);
            byteOffset += 2;
            break;
          case WavSampleFormat.pcm24:
            final clamped = v.clamp(-1.0, 1.0);
            final dither = rng != null ? nextTpdfDitherLsb(rng) : 0.0;
            final q = (clamped * int24MaxAmplitude + dither).round().clamp(
              -8388608,
              8388607,
            );
            out[byteOffset] = q & 0xFF;
            out[byteOffset + 1] = (q >> 8) & 0xFF;
            out[byteOffset + 2] = (q >> 16) & 0xFF;
            byteOffset += 3;
            break;
          case WavSampleFormat.ieeeFloat32:
            final clamped = v.clamp(-1.0, 1.0);
            view.setFloat32(byteOffset, clamped, Endian.little);
            byteOffset += 4;
            break;
        }
      }
    }

    return out;
  }

  /// Codifica un buffer monoaural [Float64List] a RIFF/WAVE en el [format] indicado.
  static Uint8List encodeMono(
    List<double> samples, {
    int sampleRate = 44100,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
    int ditherSeed = defaultDitherSeed,
    bool applySoftLimiter = false,
    double inputScale = 1.0,
  }) {
    return encodeChannels(
      channels: <List<double>>[samples],
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      ditherSeed: ditherSeed,
      applySoftLimiter: applySoftLimiter,
      inputScale: inputScale,
    );
  }

  /// Metodo de instancia compatible para codificacion monoaural 16-bit PCM.
  Uint8List encodeMono16Bit(
    List<double> samples, {
    int sampleRate = 44100,
    bool enableTpdfDither = true,
    int ditherSeed = defaultDitherSeed,
    bool applySoftLimiter = false,
    double inputScale = 1.0,
  }) {
    return encodeMono(
      samples,
      sampleRate: sampleRate,
      format: WavSampleFormat.pcm16,
      enableTpdfDither: enableTpdfDither,
      ditherSeed: ditherSeed,
      applySoftLimiter: applySoftLimiter,
      inputScale: inputScale,
    );
  }

  /// Codifica dos canales planares ([left], [right]) en archivo RIFF/WAVE estereo.
  static Uint8List encodeStereo({
    required Float64List left,
    required Float64List right,
    int sampleRate = 44100,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
    int ditherSeed = defaultDitherSeed,
    bool applySoftLimiter = false,
    double inputScale = 1.0,
  }) {
    return encodeChannels(
      channels: <Float64List>[left, right],
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      ditherSeed: ditherSeed,
      applySoftLimiter: applySoftLimiter,
      inputScale: inputScale,
    );
  }

  /// Codifica un buffer intercalado [Float32List] (L, R, L, R...) a RIFF/WAVE.
  static Uint8List encodeInterleaved({
    required Float32List samples,
    int sampleRate = 44100,
    int numChannels = 2,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
    int ditherSeed = defaultDitherSeed,
    bool applySoftLimiter = false,
  }) {
    final safeChannels = math.max(1, numChannels);
    final int frameCount = samples.length ~/ safeChannels;
    final planar = List<Float64List>.generate(
      safeChannels,
      (_) => Float64List(frameCount),
      growable: false,
    );
    for (int f = 0; f < frameCount; f++) {
      final int base = f * safeChannels;
      for (int ch = 0; ch < safeChannels; ch++) {
        planar[ch][f] = samples[base + ch];
      }
    }
    return encodeChannels(
      channels: planar,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      ditherSeed: ditherSeed,
      applySoftLimiter: applySoftLimiter,
    );
  }

  /// Decodifica bytes WAV delegando en [OfflineWavDecoder.decode].
  static DecodedWavAudio decode(Uint8List wavBytes) =>
      OfflineWavDecoder.decode(wavBytes);

  /// Valida y decodifica bytes WAV de forma estricta via [OfflineWavDecoder.decodeStrict].
  static DecodedWavAudio decodeStrict(Uint8List wavBytes) =>
      OfflineWavDecoder.decodeStrict(wavBytes);

  /// Valida la integridad RIFF/WAVE via [OfflineWavDecoder.validateStrict].
  static void validateStrict(
    Uint8List wavBytes, {
    bool allowExtendedPcmBitDepths = false,
  }) => OfflineWavDecoder.validateStrict(
    wavBytes,
    allowExtendedPcmBitDepths: allowExtendedPcmBitDepths,
  );

  /// Intenta decodificar bytes WAV retornando `null` si el buffer es invalido o corrupto.
  DecodedWavAudio? tryDecode(Uint8List wavBytes) {
    try {
      return OfflineWavDecoder.decode(wavBytes);
    } on FormatException {
      return null;
    }
  }

  /// Decodifica bytes WAV a un buffer monoaural [Float32List] normalizado `[-1.0, 1.0]`,
  /// retornando un arreglo vacio ante cabeceras invalidas o buffers corruptos.
  static Float32List decodeMonoFloat32OrEmpty(Uint8List wavBytes) {
    if (wavBytes.length < standardHeaderBytes) return Float32List(0);
    try {
      final decoded = OfflineWavDecoder.decode(wavBytes);
      final out = Float32List(decoded.samples.length);
      for (int i = 0; i < decoded.samples.length; i++) {
        out[i] = decoded.samples[i];
      }
      return out;
    } on FormatException {
      return Float32List(0);
    }
  }

  /// Extrae envolvente de picos normalizados `[0.0, 1.0]` para pintado rapido en UI.
  List<double> extractPeaks(List<double> samples, {int bucketCount = 64}) {
    if (samples.isEmpty || bucketCount <= 0) {
      return const <double>[];
    }
    final step = math.max(1, samples.length ~/ bucketCount);
    final peaks = <double>[];
    for (
      int i = 0;
      i < samples.length && peaks.length < bucketCount;
      i += step
    ) {
      double maxAbs = 0.0;
      final end = math.min(samples.length, i + step);
      for (int j = i; j < end; j++) {
        final a = samples[j].abs();
        if (a > maxAbs) {
          maxAbs = a;
        }
      }
      peaks.add(maxAbs.clamp(0.0, 1.0));
    }
    return peaks;
  }
}
