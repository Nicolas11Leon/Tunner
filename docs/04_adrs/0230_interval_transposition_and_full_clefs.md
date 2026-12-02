# ADR 0230: Transposición por Intervalo, Armaduras Transpuestas y Claves Completas

- **Estado:** `Approved`
- **Fecha:** `2026-12-02`
- **Dominio:** `Instrument / Sheet Music / Score Editor`

## Contexto y Problema
Las implementaciones anteriores de transposición instrumental dependían de sumas de semitonos enteros y conversiones MIDI directas que causaban errores de enarmonía (ej. `Bb4` renderizado como `La#4`), pérdida de armaduras al transponer, ausencia de claves de Do en 3a/4a y Sol-8 en el renderizador, y transposición inexacta por punto flotante en el editor con pérdida de ligaduras en notas divididas por barras de compás.

## Decisión
1. Adoptar `Interval`, `SpelledPitch` y `Key.transpose` de `package:tunner/core/domain/theory/theory.dart` como única fuente de verdad para toda transposición instrumental y armaduras transpuestas.
2. Soportar formalmente los 8 instrumentos transpositores principales (Clarinete Sib, Sax Alto Mib, Sax Tenor Sib, Trompeta Sib, Corno Francés Fa, Corno Inglés Fa, Piccolo, Guitarra/Contrabajo).
3. Añadir soporte completo para claves de Do en 3a (alto), Do en 4a (tenor) y Sol-8 (treble 8va) en `RealSheetMusicPainter` y `ScoreTree`.
4. Refactorizar `ScoreEditorController` para transponer mediante `Interval` y dividir notas que cruzan compases insertando ligaduras automáticas (`tie`).

## Consecuencias
- Transposición estrictamente diatónica y cromática correcta sin artefactos enarmónicos.
- Renderizado visual profesional acorde a estándares SMuFL para todas las claves.
- Cobertura robusta de pruebas en `test/features/instrument/a2_us_3_8_transposition_and_clefs_test.dart`.
