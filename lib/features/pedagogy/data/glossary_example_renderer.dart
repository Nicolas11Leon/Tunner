import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/audio/domain/canonical_wav_codec.dart';
import '../../../core/domain/theory/pitch_converter.dart';
import '../domain/music_glossary.dart';

/// Genera ejemplos breves fuera del hilo de interfaz.
class GlossaryExampleRenderer {
  static const sampleRate = 22050;

  static Uint8List render(List<GlossaryTone> tones) {
    if (tones.isEmpty ||
        tones.any(
          (t) =>
              t.midi < 0 ||
              t.midi > 127 ||
              t.startMs < 0 ||
              t.durationMs <= 0 ||
              t.startMs + t.durationMs > 5000,
        )) {
      throw ArgumentError('Ejemplo musical inválido.');
    }
    final endMs = tones.map((t) => t.startMs + t.durationMs).reduce(math.max);
    final samples = Float64List((endMs * sampleRate / 1000).ceil());
    final ramp = (sampleRate * 0.010).round();
    for (final tone in tones) {
      final start = (tone.startMs * sampleRate / 1000).round();
      final count = (tone.durationMs * sampleRate / 1000).round();
      final frequency = PitchConverter.midiToFrequency(tone.midi);
      for (var i = 0; i < count && start + i < samples.length; i++) {
        final envelope = math.min(
          1.0,
          math.min(i / ramp, (count - 1 - i) / ramp),
        );
        samples[start + i] +=
            envelope * math.sin(2 * math.pi * frequency * i / sampleRate);
      }
    }
    var peak = 0.0;
    for (final sample in samples) {
      peak = math.max(peak, sample.abs());
    }
    if (peak > 0) {
      for (var i = 0; i < samples.length; i++) {
        samples[i] *= 0.65 / peak;
      }
    }
    return CanonicalWavCodec.encodeMono(
      samples,
      sampleRate: sampleRate,
      enableTpdfDither: false,
    );
  }
}

/// La tarea captura únicamente los eventos, aptos para un isolate.
Uint8List Function() renderGlossaryJob(List<GlossaryTone> tones) =>
    () => GlossaryExampleRenderer.render(tones);
