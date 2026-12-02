# Plan de Implementacion: A2-US-3.4 Nucleo Temporal PPQ 960 y Migrador de Proyectos

## Metadatos del Plan

- **ID del Plan:** `PLAN-P3-THEORY-2026-334`
- **Titulo de la Implementacion:** Tiempo PPQ 960: duraciones, tuplas, compases aditivos, tempo map y migrador
- **Fase del Proyecto:** Fase 3
- **Estado:** Completado
- **ADR Relacionado:** [0226_ppq_960_timing_and_project_migration.md](../04_adrs/0226_ppq_960_timing_and_project_migration.md)
- **Documento Funcional Base:** [DOC_A2_US_3_4_ppq_960_timing.md](../03_technical_specifications/DOC_A2_US_3_4_ppq_960_timing.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Dotar a Tunner de un nucleo temporal unico en Dart puro (`lib/core/domain/theory/`) con resolucion `ppq = 960`, duraciones musicales exactas (figuras hasta 1/128, doble puntillo y tuplas), compases aditivos y compuestos con pulso explicito, `TempoMap`, `KeyMap`, `Anacrusis`, funcion unica `ticksToMs(tick, tempoMap)` conectada a metronomo, playback, transcripcion y MIDI, y migrador reversible de `HierarchicalScore` y archivos `.tunner` con `schemaVersion` y respaldo `.bak`.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Nuevo modulo puro `lib/core/domain/theory/` (`timing_constants.dart`, `musical_duration.dart`, `time_signature.dart`, `tempo_map.dart`, `key_map.dart`, `anacrusis.dart`, `theory.dart`).
  - Extension retrocompatible de `HierarchicalScore`, `MeasureEntity` y `TimeSignature` en `score_tree.dart` con `schemaVersion` y soporte PPQ 960.
  - Unificacion de calculos ms/tempo en metronomo, playback, transcripcion, MIDI, DSL y `TunerViewModel` usando `ticksToMs`.
  - Migrador de `HierarchicalScore` y archivos `.tunner` (ZIP y TUNP) con `schemaVersion` y respaldo `.bak` reversible.
  - Suite de pruebas `test/core/domain/theory/a2_us_3_4_ppq_960_timing_test.dart`.
- **Excluido (Out-of-Scope):**
  - `SpelledPitch`, `Interval`, `Key`, `Scale` y `ChordSymbol` (cubiertos por A2-US-3.1).
  - Motor nativo en C / miniaudio (Fase 4).
  - Reescritura completa del renderizado SMuFL de tuplas en `RealSheetMusicPainter` (Fase 3 P3.4).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5`
  - Flutter SDK: `3.41.x` estable
  - Dependencias: cero dependencias externas en `lib/core/domain/theory/` (Dart puro). `archive` y `crypto` unicamente en infraestructura de empaquetado ya existente.
- **Riesgo Tecnologico:**
  - Introduce dependencias nativas o FFI: No.
  - Afecta el rendimiento del bucle principal de Flutter: No; la aritmetica entera en PPQ 960 y `ticksToMs` es determinista y sin asignaciones en loops de audio.
  - Riesgo de colision de nombres (`Duration` vs `dart:core.Duration` y `TimeSignature` en `score_tree.dart`): Mitigado usando `MusicalDuration` en `theory/` y delegacion limpia en `score_tree.dart`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 0: Documentacion y Test de Reproduccion de Defectos
- [x] Redactar DOC, PLAN y ADR 0226 siguiendo las plantillas canonicas.
- [x] Escribir `test/core/domain/theory/a2_us_3_4_ppq_960_timing_test.dart` reproduciendo los defectos antes de la correccion.

### Paso 1: Capa de Dominio (`lib/core/domain/theory/` y Migradores Puros)
- [x] Implementar `ppq = 960`, `MusicalDuration`, `TupletRatio`, `TimeSignature`, `TempoMap`, `KeyMap`, `Anacrusis` y `ticksToMs`.
- [x] Actualizar `score_tree.dart` con `schemaVersion`, `ticksPerQuarter`, `TempoMap`, `KeyMap`, `Anacrusis` y correccion de `4/32`.
- [x] Implementar `HierarchicalScoreMigrator` y `TunnerProjectMigrator`.

### Paso 2: Capa de Infraestructura / Datos y Consumidores Unificados
- [x] Unificar `MetronomeService`, `OfflineMetronomeTrackGenerator` y `StudioMasterClockService` sobre `ticksToMs`.
- [x] Unificar `ScorePlaybackCoordinator`, `StemAudioSynthesizer`, `OfflineScoreWavRenderer` y `TunnerDslInterpreter` sobre `ticksToMs`.
- [x] Unificar `LiveTranscriptionEngine`, `PolyphonicTranscriptionEngine` y `AudioToScoreTranscriptionEngine` sobre `ticksToMs`.
- [x] Unificar `CanonicalMidiExporter` y `MidiScoreParser` sobre `ticksToMs` y soporte PPQ 960.
- [x] Implementar migradores de archivo `.tunner` con respaldo `.bak` reversible en `core/packaging/infrastructure/` y `features/project_format/data/`.

### Paso 3: Capa de Presentacion (ViewModels y Controladores)
- [x] Reemplazar calculos inline `60000.0 / bpm / 4.0` en `ScoreEditorController` y `TunerViewModel` por `ticksToMs`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Formatear exclusivamente archivos creados o modificados con `dart format`.
- [x] Ejecutar `flutter analyze --no-pub` (0 issues).
- [x] Ejecutar `flutter test --no-pub` sobre tests nuevos y afectados (score, metronomo, playback, MIDI, transcripcion, packaging, arquitectura).

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` (`8f5a9c2`).
- **Mitigacion en Runtime para Proyectos `.tunner`:** Cada migracion de archivo `.tunner` escribe los bytes originales exactos en `<archivo>.bak` antes de sustituir atomicamente el archivo principal, permitiendo restauracion bit-a-bit via `restoreFromBackup`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md).
- [ ] Cero imports de Flutter, `dart:io` o `features/` en `lib/core/domain/theory/`.
- [ ] `ticksToMs(tick, tempoMap)` utilizado como fuente unica en metronomo, playback, transcripcion y MIDI.
- [ ] Pruebas unitarias, de integracion y arquitectura pasando al 100%.
- [ ] Documentacion tecnica, plan y ADR 0226 redactados sin emojis.
