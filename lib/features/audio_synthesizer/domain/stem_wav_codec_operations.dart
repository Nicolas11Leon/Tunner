part of 'stem_audio_synthesizer.dart';

mixin _StemWavCodecOperations {
  /// Convierte un búfer de muestras en punto flotante (escala PCM 16-bit) a un archivo canónico WAV mono.
  Uint8List floatBufferToWav({
    required Float64List buffer,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    return CanonicalWavCodec.encodeMono(
      buffer,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
      inputScale: 32768.0,
    );
  }

  /// Convierte dos búferes de muestras (Izquierda y Derecha, escala PCM 16-bit) a un archivo canónico WAV estéreo (2 canales).
  Uint8List floatStereoBufferToWav({
    required Float64List leftBuffer,
    required Float64List rightBuffer,
    int sampleRate = StemAudioSynthesizer.defaultSampleRate,
    WavSampleFormat format = WavSampleFormat.pcm16,
    bool enableTpdfDither = true,
  }) {
    return CanonicalWavCodec.encodeStereo(
      left: leftBuffer,
      right: rightBuffer,
      sampleRate: sampleRate,
      format: format,
      enableTpdfDither: enableTpdfDither,
      applySoftLimiter: format != WavSampleFormat.ieeeFloat32,
      inputScale: 32768.0,
    );
  }

  static String _sanitizeFileSlug(String raw, {String fallback = 'track'}) {
    final slug = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_\-]'), '_');
    return slug.isEmpty ? fallback : slug;
  }

  static bool _hasRiffWaveHeader(Uint8List bytes) {
    if (bytes.length < CanonicalWavCodec.standardHeaderBytes) return false;
    return bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45;
  }

  static ({Float64List left, Float64List right, int frameCount})?
  _decodeAndResampleRecordedTake(
    Uint8List? recordedBytes, {
    required int targetSampleRate,
    ResampleQuality quality = ResampleQuality.windowedSinc,
  }) {
    if (recordedBytes == null || recordedBytes.isEmpty) return null;

    if (_StemWavCodecOperations._hasRiffWaveHeader(recordedBytes)) {
      final decoded = CanonicalWavCodec.decode(recordedBytes);
      if (decoded.frameCount == 0) return null;
      final Float64List srcL =
          decoded.channels >= 2 && decoded.channelSamples.length >= 2
          ? decoded.channelSamples[0]
          : decoded.samples;
      final Float64List srcR =
          decoded.channels >= 2 && decoded.channelSamples.length >= 2
          ? decoded.channelSamples[1]
          : decoded.samples;
      final resampled = AudioResampler.resampleStereo(
        left: srcL,
        right: srcR,
        sourceRate: decoded.sampleRate,
        targetRate: targetSampleRate,
        quality: quality,
      );
      final frames = math.min(resampled.left.length, resampled.right.length);
      if (frames <= 0) return null;
      return (left: resampled.left, right: resampled.right, frameCount: frames);
    }

    // Compatibilidad retroactiva para buffers PCM16 crudos sin cabecera RIFF.
    final int sampleCount = recordedBytes.lengthInBytes ~/ 2;
    if (sampleCount <= 0) return null;
    final view = ByteData.sublistView(recordedBytes);
    final mono = Float64List(sampleCount);
    for (int i = 0; i < sampleCount; i++) {
      mono[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return (left: mono, right: mono, frameCount: sampleCount);
  }
}
