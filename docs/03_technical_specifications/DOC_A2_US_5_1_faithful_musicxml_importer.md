# Documentación Técnica: Importador MusicXML Fiel (Ortografía, Transposición, Tuplas y Tempo)

- **ID del Documento:** `DOC-AUDIO-2026-0252`
- **Título Oficial:** Especificación Técnica del Importador MusicXML Fiel para Tunner
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Última Modificación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría 2 (A2-US-5.1)
- **Autor / Revisor Principal:** Equipo de Arquitectura de Audio y Partituras Tunner

---

## 1. Resumen Ejecutivo

Este documento especifica los fundamentos arquitectónicos y algorítmicos para el importador MusicXML de Tunner (`MusicXmlScoreParser` y `CompressedMusicXmlParser`). Garantiza la ingesta sin pérdidas de partituras digitales complejas manteniendo la ortografía enarmónica exacta, la transposición instrumental, la resolución geométrica de tuplas sobre `PPQ = 960` y la sincronización temporal mediante `TempoMap`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Los parsers MusicXML convencionales suelen convertir las alturas musicales directamente a números enteros MIDI (0-127), perdiendo la distinción enarmónica crucial para la educación musical (por ejemplo, disociar `Bb4` de `A#4`, o `Cb4` de `B3`). Asimismo, ignoran elementos de transposición instrumental (`<transpose>`), calculan tuplas con errores de redondeo acumulativos y colapsan compases con denominadores finos como `3/32`.

### 2.2 Fundamento Teórico y Musical
- **Ortografía Diatónica (`SpelledPitch`):** Representación inmutable basada en el grado natural (`PitchStep` `C`..`B`), alteración cromática en semitonos (`[-2, +2]`) y octava científica (`[-1, 9]`).
- **Transposición Instrumental:**
  $$\text{Pitch}_{\text{concierto}} = \text{Pitch}_{\text{escrito}} + \text{Transposición Diatónica/Cromática}$$
- **Tuplas (`Time-Modification`):**
  $$\text{Duración}_{\text{tupla}} = \text{Duración}_{\text{base}} \cdot \frac{\text{normal-notes}}{\text{actual-notes}}$$
  Calculado sobre la resolución canónica de alta precisión `PPQ = 960`.

---

## 3. Especificación Funcional Detallada

- **REQ-01:** Parseo directo de `<step>`, `<alter>` y `<octave>` hacia `SpelledPitch` preservando enarmonía.
- **REQ-02:** Conversión automática de notas de instrumentos transpositores (ej. Clarinete en Sib, Trompa en Fa) a altura de concierto usando `<transpose>`.
- **REQ-03:** Resolución exacta de tuplas y soporte para compases de alta división (`3/32`, etc.).
- **REQ-04:** Generación de `TempoMap` con soporte para `<sound tempo="...">` y modo tonal en armaduras (`<key><mode>`).
- **REQ-05:** Descompresión en memoria segura contra Zip Slip para archivos comprimidos `.mxl`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (`lib/features/universal_importer/domain/` y `lib/core/domain/theory/`)
Uso exclusivo de entidades inmutables de teoría musical (`SpelledPitch`, `TempoMap`, `TimeSignature`).

### 4.2 Capa de Datos (`lib/features/universal_importer/data/`)
Procesamiento DOM XML eficiente en Dart puro mediante la librería `xml` y decodificación ZIP en memoria con `archive`.

---

## 5. Criterios de Rendimiento y Benchmarking
- **Latencia de parseo:** $< 50\text{ ms}$ para partituras de hasta 100 compases.
- **Cero bloqueos:** Operaciones síncronas optimizadas y asíncronas no bloqueantes.

---

## 6. Plan de Pruebas y Validación (QA)
- Pruebas unitarias completas en `test/features/universal_importer/a2_us_5_1_faithful_musicxml_importer_test.dart`.
