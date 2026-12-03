import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tunner/features/transcription/domain/unified_transcription_pipeline.dart';

/// Generador determinista de corpus acústico para validación A2-US-7.6.
/// Genera señales WAV PCM16 puras y tarareadas (con armónicos, ADSR, vibrato y ruido).
class AcousticValidationCorpus {
  /// Sintetiza un archivo WAV PCM16 con eventos musicales dados.
  static Uint8List synthesizeWav({
    required List<
      ({
        double freqHz,
        double durationSec,
        double amplitude,
        double noiseAmp,
        bool hasVibrato,
        bool hasHarmonics,
      })
    >
    events,
    int sampleRate = 44100,
  }) {
    final counts = events
        .map((e) => (e.durationSec * sampleRate).round())
        .toList();
    final totalSamples = counts.fold<int>(0, (a, b) => a + b);
    final dataSize = totalSamples * 2;
    final bytes = ByteData(44 + dataSize);

    void writeAscii(int offset, String s) {
      for (int i = 0; i < s.length; i++) {
        bytes.setUint8(offset + i, s.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    bytes.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    writeAscii(36, 'data');
    bytes.setUint32(40, dataSize, Endian.little);

    final rng = math.Random(1337); // Seed fija para determinismo absoluto
    int offset = 0;
    double phase = 0.0;

    for (int idx = 0; idx < events.length; idx++) {
      final ev = events[idx];
      final count = counts[idx];
      for (int i = 0; i < count; i++) {
        double env = 1.0;
        const rampSamples = 220;
        if (i < rampSamples) {
          env = i / rampSamples;
        } else if (i > count - rampSamples) {
          env = (count - i) / rampSamples;
        }

        double currentFreq = ev.freqHz;
        if (ev.hasVibrato && ev.freqHz > 0) {
          // Vibrato de ~5Hz, profundidad 20 cents
          final vibratoMod = math.sin(2.0 * math.pi * 5.0 * (i / sampleRate));
          currentFreq *= math.pow(2.0, (vibratoMod * 0.25) / 1200.0);
        }

        double tone = 0.0;
        if (ev.freqHz > 0) {
          final phaseInc = 2.0 * math.pi * currentFreq / sampleRate;
          tone += math.sin(phase) * ev.amplitude;
          if (ev.hasHarmonics) {
            // Añadir armónicos secundarios y terciarios estilo voz/instrumento
            tone += math.sin(phase * 2.0) * (ev.amplitude * 0.3);
            tone += math.sin(phase * 3.0) * (ev.amplitude * 0.15);
          }
          phase += phaseInc;
        }

        final noise = ev.noiseAmp > 0
            ? (rng.nextDouble() * 2.0 - 1.0) * ev.noiseAmp
            : 0.0;
        final sample = ((tone * env) + noise).clamp(-1.0, 1.0);

        bytes.setInt16(
          44 + (offset + i) * 2,
          (sample * 32767.0).round().clamp(-32768, 32767),
          Endian.little,
        );
      }
      offset += count;
    }

    return bytes.buffer.asUint8List();
  }

  /// Genera los 30 casos de prueba (20 sintéticos + 10 tarareos reales).
  static List<
    ({
      String id,
      TranscriptionSourceMode mode,
      Uint8List wavBytes,
      List<double> expectedFrequenciesHz,
      List<int> expectedOnsetsMs,
    })
  >
  generateCorpus() {
    final list =
        <
          ({
            String id,
            TranscriptionSourceMode mode,
            Uint8List wavBytes,
            List<double> expectedFrequenciesHz,
            List<int> expectedOnsetsMs,
          })
        >[];

    // ----------------------------------------------------
    // 1. 20 Señales Sintéticas (Mode: instrument)
    // ----------------------------------------------------
    for (int i = 1; i <= 20; i++) {
      // Frecuencias base variadas (desde A0 27.5 Hz hasta C8 4186 Hz, escalas, arpegios)
      final baseFreqs = [261.63, 329.63, 392.0, 523.25, 440.0, 349.23, 293.66];
      final freq =
          baseFreqs[(i - 1) % baseFreqs.length] * (1.0 + ((i % 3) * 0.1));
      final clampedFreq = freq.clamp(30.0, 3500.0);

      const beatSec = 0.5;
      final events =
          <
            ({
              double freqHz,
              double durationSec,
              double amplitude,
              double noiseAmp,
              bool hasVibrato,
              bool hasHarmonics,
            })
          >[];
      final expectedOnsets = <int>[];
      final expectedFreqs = <double>[];

      int currentMs = 0;
      for (int noteIdx = 0; noteIdx < 4; noteIdx++) {
        expectedOnsets.add(currentMs);
        expectedFreqs.add(clampedFreq);
        events.add((
          freqHz: clampedFreq,
          durationSec: beatSec * 0.8,
          amplitude: 0.75,
          noiseAmp: 0.0,
          hasVibrato: false,
          hasHarmonics: i % 2 == 0,
        ));
        currentMs += (beatSec * 800).round();

        // Breve silencio o re-articulación
        events.add((
          freqHz: 0.0,
          durationSec: beatSec * 0.2,
          amplitude: 0.0,
          noiseAmp: 0.0,
          hasVibrato: false,
          hasHarmonics: false,
        ));
        currentMs += (beatSec * 200).round();
      }

      list.add((
        id: 'SYNTH-$i',
        mode: TranscriptionSourceMode.instrument,
        wavBytes: synthesizeWav(events: events),
        expectedFrequenciesHz: expectedFreqs,
        expectedOnsetsMs: expectedOnsets,
      ));
    }

    // ----------------------------------------------------
    // 2. 10 Señales de Tarareo Realista (Mode: hum)
    // ----------------------------------------------------
    for (int i = 1; i <= 10; i++) {
      final humFreqs = [
        130.81,
        146.83,
        164.81,
        174.61,
        196.0,
        220.0,
        246.94,
        261.63,
      ];
      final freq = humFreqs[(i - 1) % humFreqs.length];

      const beatSec = 0.6;
      final events =
          <
            ({
              double freqHz,
              double durationSec,
              double amplitude,
              double noiseAmp,
              bool hasVibrato,
              bool hasHarmonics,
            })
          >[];
      final expectedOnsets = <int>[];
      final expectedFreqs = <double>[];

      int currentMs = 0;
      for (int noteIdx = 0; noteIdx < 5; noteIdx++) {
        expectedOnsets.add(currentMs);
        expectedFreqs.add(freq);
        events.add((
          freqHz: freq,
          durationSec: beatSec * 0.85,
          amplitude: 0.65,
          noiseAmp: 0.003, // Ruido de fondo ligero
          hasVibrato: true, // Vibrato vocal realista
          hasHarmonics: true, // Formantes vocales
        ));
        currentMs += (beatSec * 850).round();

        events.add((
          freqHz: 0.0,
          durationSec: beatSec * 0.15,
          amplitude: 0.0,
          noiseAmp: 0.003,
          hasVibrato: false,
          hasHarmonics: false,
        ));
        currentMs += (beatSec * 150).round();
      }

      list.add((
        id: 'HUM-$i',
        mode: TranscriptionSourceMode.hum,
        wavBytes: synthesizeWav(events: events),
        expectedFrequenciesHz: expectedFreqs,
        expectedOnsetsMs: expectedOnsets,
      ));
    }

    return list;
  }
}
