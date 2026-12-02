# Documentacion Tecnica: DOC-DOMINIO-2026-035 - Modelo de Cancion Completa y Partes Musicales

- **ID del Documento:** `DOC-DOMINIO-2026-035`
- **Titulo Oficial:** `Modelo de Cancion Completa: Partes, Notas Expresivas, Forma y Percusion GM`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 3`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion detalla la arquitectura de dominio para el modelo de partitura u obra musical completa (`FullSongScore`) en Tunner. Se definen las estructuras para partes instrumentales (`Part`), notas con atributos expresivos (`ExpressiveNote`), validacion por voz de compases (`TheoryMeasure`), estructuras formales y de repeticion (`SongForm`, `Section`), pista de acordes armónicos (`ChordTrack`), metadatos y mapeo de percusion General MIDI (`GmPercussionMap`). Todo el modulo opera en Dart puro sin dependencias de UI.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Anteriormente, el nucleo de teoria cubria duraciones, compases, notas deletreadas e intervalos de forma aislada, pero carecia de un modelo jerarquico unificado para representar una cancion completa con multiples voces, instrumentos, dinamicas, articulaciones, formas musicales y percusion MIDI.

### 2.2 Fundamento Teorico / Físico / Musical
La duracion total se calcula en ticks canonicos con PPQ = 960. Los compases validan que la suma exacta de ticks en cada voz independiente coincida con la capacidad del compas segun su `TimeSignature`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `Part` encapsula parametros MIDI (programa, banco, canal, transpose, range, staves).
- **REQ-02:** `ExpressiveNote` soporta altura opcional, duracion, voz, ligadura, velocidad, dinamica, articulaciones, slur, letra y gracia.
- **REQ-03:** `TheoryMeasure` valida estrictamente la suma de ticks por voz contra el compas.
- **REQ-04:** `SongForm` y `Section` soportan repeticiones, voltas y marcas de navegacion (D.C., D.S., Coda).
- **REQ-05:** `FullSongScore` provee serializacion bidireccional `toJson`/`fromJson`.

### 3.2 Casos de Borde y Condiciones de Error
- Compases con desajuste de duracion por voz generan excepcion de validacion.
- Notas con voz invalida o duracion cero son rechazadas.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
Entidades inmutables en `lib/core/domain/theory/`:
- `Part`, `StaveConfig`
- `ExpressiveNote`, `NoteTie`
- `TheoryMeasure`
- `Section`, `SongForm`, `VoltaRule`
- `ChordTrack`
- `SongMetadata`
- `GmPercussionMap`
- `FullSongScore`

---

## 5. Criterios de Rendimiento y Benchmarking

- Operaciones de serializacion y validacion de medidas en tiempo constante o lineal respecto al numero de notas.
- Memoria determinista sin fugas.

---

## 6. Plan de Pruebas y Validación (QA)

- Pruebas unitarias completas en `test/core/domain/theory/a2_us_3_5_full_song_model_test.dart`.

---

## 7. Referencias Técnicas y Bibliografía

1. Especificacion General MIDI Level 1.
2. W3C MusicXML 4.0 Standard.
