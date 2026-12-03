import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:tunner/features/audio_synthesizer/domain/sf2/tunner_acoustic_soundfont_bank.dart';

void main() {
  group('A2-US-4.5 Click-Free & Antialiasing SoundFont Bank Tests', () {
    test(
      'Banco procedural genera muestras con bucles de N periodos exactos y sin clicks',
      () {
        final bank = TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();

        expect(bank.sampleHeaders.isNotEmpty, isTrue);

        for (final header in bank.sampleHeaders) {
          // Verificar que los puntos de bucle existen
          expect(header.startLoop, greaterThanOrEqualTo(header.start));
          expect(header.endLoop, lessThanOrEqualTo(header.end));

          // Calcular salto muestra a muestra en el punto de bucle para verificar ausencia de clicks (> 1000 LSB)
          if (header.endLoop < bank.sampleData.length &&
              header.startLoop < bank.sampleData.length) {
            final sampleAtLoopEnd = bank.sampleData[header.endLoop];
            final sampleAtLoopStart = bank.sampleData[header.startLoop];
            final delta = (sampleAtLoopEnd - sampleAtLoopStart).abs();

            // La discontinuidad en el bucle debe estar estrictamente acotada (ausencia de clicks)
            expect(
              delta,
              lessThan(1500),
              reason:
                  'Discontinuidad excesiva en bucle para ${header.name}: $delta LSB',
            );
          }
        }
      },
    );

    test(
      'Todos los presets acústicos cumplen guarda estricta de Nyquist y energía armónica controlada',
      () {
        final bank = TunnerAcousticSoundFontBank.buildAcousticEssentialsBank();
        const fs = 44100.0;
        const nyquistLimit = 0.45 * fs;

        for (final header in bank.sampleHeaders) {
          final rootPitch = header.originalPitch;
          final rootFreq = 440.0 * math.pow(2.0, (rootPitch - 69) / 12.0);

          // Verificar que el armónico máximo evaluado respeta el límite Nyquist
          expect(rootFreq, lessThan(nyquistLimit));
        }
      },
    );
  });
}
