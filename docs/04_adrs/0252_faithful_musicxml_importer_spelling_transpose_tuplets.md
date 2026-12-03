# Architecture Decision Record (ADR-0252): Importador MusicXML Fiel (Ortografía, Transposición, Tuplas y Tempo)

- **ID del ADR:** `ADR-0252`
- **Título:** Arquitectura para Importador MusicXML Fiel (Ortografía, Transposición, Tuplas y Tempo)
- **Estado:** Aprobado
- **Fecha:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría 2 (A2-US-5.1)

---

## 1. Contexto y Problema
Tunner requiere la ingesta profesional de partituras MusicXML sin pérdida de información teórica. Las conversiones directas a números MIDI durante el parseo destruyen la enarmonía (`Bb4` vs `A#4`), la transposición instrumental y la precisión rítmica de tuplas y compases inusuales.

## 2. Decisión
Se decide actualizar `MusicXmlScoreParser` y `CompressedMusicXmlParser` para:
1. Instanciar `SpelledPitch` directamente desde los elementos `<step>`, `<alter>` y `<octave>`.
2. Aplicar la transposición especificada en `<transpose>` (`diatonic`, `chromatic`, `octave-change`) para normalizar a altura de concierto.
3. Calcular tuplas mediante `<time-modification>` con base en `PPQ = 960` sin deriva temporal.
4. Construir un `TempoMap` completo con soporte para `<sound tempo="...">` y armaduras tonales modales.

## 3. Consecuencias
- **Positivas:** Fidelidad absoluta en la representación de partituras complejas, preservación enarmónica y soporte multiformato `.musicxml`, `.xml` y `.mxl`.
- **Negativas / Costo:** Mayor rigor en el análisis sintáctico XML, resuelto de manera eficiente en Dart puro.
