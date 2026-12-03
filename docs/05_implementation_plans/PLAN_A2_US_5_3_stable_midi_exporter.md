# Plan de Implementacion: A2-US-5.3 Exportador MIDI Estable con Ligaduras, Dinamica y Tempo Map

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-FASE5-IMPORTER-2026-53`
- **Titulo de la Implementacion:** `Exportador MIDI Estable con Ordenacion Determinista, Ligaduras, Dinamica, Modo y TempoMap (A2-US-5.3)`
- **Fase del Proyecto:** `Fase 5 (Auditoria Integral v2 - Epica P5)`
- **Estado:** `Completado`
- **ADR Relacionado:** [0245_stable_midi_exporter_ties_dynamics_tempo_map.md](../04_adrs/0245_stable_midi_exporter_ties_dynamics_tempo_map.md)
- **Documento Funcional Base:** [DOC_A2_US_5_3_stable_midi_exporter.md](../03_technical_specifications/DOC_A2_US_5_3_stable_midi_exporter.md)
- **Caso de Uso:** [230_uc_stable_midi_exporter.md](../02_use_cases/230_uc_stable_midi_exporter.md)
- **Issue / Historia:** `#352` (`TH-15`, `TH-16`, `TH-17`, `TH-18`)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Corregir los defectos de serializacion Standard MIDI File (SMF Format 0 y Format 1) en `CanonicalMidiExporter` y sus modelos asociados para garantizar archivos `.mid` deterministas, estables y musicalmente fieles:
1. **Ordenacion determinista y estable en mismo tick (`TH-15`):** Prioridad estricta `meta < ProgramChange < NoteOff < NoteOn < EndOfTrack` con desempate por indice original de insercion (`originalIndex`), evitando que `NoteOn` preceda a `ProgramChange` o a `NoteOff` del mismo pitch/canal.
2. **Fusion de ligaduras (`TH-16`):** Consolidar cadenas de notas ligadas (`tieStart`/`isTied` y `tieStop`) en un unico par `NoteOn -> NoteOff` intra-compas e inter-compas sin re-articulaciones intermedias, agrupado por `(staff, voice, midiPitch)`.
3. **Validacion estricta de alturas (`TH-17`):** Lanzar `FormatException` (`InvalidPitchFormatException`) o `ArgumentError` explicito ante nombres de nota invalidos en lugar de cualquier fallback silencioso a `C4`.
4. **Dinamica real, modo mayor/menor, EOT de compas y TempoMap completo (`TH-18`):**
   - Emitir velocity MIDI real por nota a partir de `velocity` explicita o marcacion dinamica (`ppp..fff`, `sfz`, `fp`).
   - Emitir modo mayor (`0x00`) o menor (`0x01`) real en el meta evento `0xFF 0x59` (Key Signature) desde `KeyMap` y/o `MeasureEntity.keyMode`.
   - Alinear `EndOfTrack` (`0xFF 0x2F 0x00`) al final metrico exacto del ultimo compas de la partitura en todas las pistas.
   - Exportar integramente todos los eventos del `TempoMap` (`0xFF 0x51 0x03`), incluyendo cambios por escalon (`step`) y rampas lineales (`linear`), sin sobrescribir `score.tempoMap` cuando `bpm` no se especifique explicitamente.
   - Soportar ademas exportacion directa de `FullSongScore` (`ExpressiveNote`, `Part`, `TheoryMeasure`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/universal_importer/domain/canonical_midi_exporter.dart`
  - Extension retrocompatible de `HierarchicalNote` (`tieStop`, `velocity`, `dynamicMarking`) y `MeasureEntity` (`keyMode`) en `lib/features/sheet_music/domain/score_tree.dart` y propagacion de `keyMode` en `lib/features/sheet_music/domain/hierarchical_score_migrator.dart`.
  - Pruebas unitarias y de regresion en `test/features/universal_importer/a2_us_5_3_stable_midi_exporter_test.dart`.
  - Documentacion tecnica, plan, ADR 0245 y caso de uso 230.
- **Excluido (Out-of-Scope):**
  - Modificacion de `MidiScoreParser` (cubierto por A2-US-5.4 / Issue `#353`).
  - Modificacion de `CanonicalMusicXmlExporter` o `CanonicalAbcExporter` (cubiertos por A2-US-5.2 y A2-US-5.5).
  - Cambios en `test/golden_notation/notation_roundtrip_corpus_test.dart` ligados a parsers pendientes.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (Pure Dart en capa de dominio).
  - Flutter SDK: Canal estable oficial.
  - Dependencias externas: Cero dependencias nuevas; reutiliza exclusivamente `lib/core/domain/theory/theory.dart` (`PitchConverter`, `TempoMap`, `KeyMap`, `KeyMode`, `FullSongScore`, `timing_constants.dart`).
- **Riesgo Tecnologico:**
  - Introduce FFI? No.
  - Afecta el rendimiento del bucle principal de Flutter? No; serializacion sincrona O(N log N) sobre arreglos de bytes en memoria (`BytesBuilder`).

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Previa y Especificacion
- [x] Lectura de `AGENTS.md` y plantillas canonicas.
- [x] Creacion de `PLAN_A2_US_5_3_stable_midi_exporter.md`, `DOC_A2_US_5_3_stable_midi_exporter.md`, `0245_stable_midi_exporter_ties_dynamics_tempo_map.md` y `230_uc_stable_midi_exporter.md`.

### Paso 2: Pruebas Previas (TDD)
- [x] Redaccion de `test/features/universal_importer/a2_us_5_3_stable_midi_exporter_test.dart` cubriendo ordenacion determinista en mismo tick, fusion de ligaduras intra/inter-compas y encadenadas, error explicito ante nombres invalidos, velocity por nota/dinamica, modo mayor/menor en `0x59`, `EndOfTrack` alineado al final de compas y exportacion completa de `TempoMap`.

### Paso 3: Capa de Dominio (Entidades y Exportador MIDI)
- [x] Extender de forma retrocompatible `HierarchicalNote` (`tieStop`, `velocity`, `dynamicMarking`) y `MeasureEntity` (`keyMode`) en `lib/features/sheet_music/domain/score_tree.dart` y `hierarchical_score_migrator.dart`.
- [x] Implementar ordenacion determinista por `(absoluteTick, priority, originalIndex)` en `CanonicalMidiExporter`.
- [x] Implementar fusion de cadenas ligadas (`tieStart`/`isTied` + `tieStop`) agrupada por `(staff, voice, midiPitch)`.
- [x] Implementar resolucion de velocity dinamica, codificacion de modo en `0x59`, alineacion de `EndOfTrack` al final exacto del ultimo compas, exportacion completa de `TempoMap` (step y linear) y soporte de `FullSongScore`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Ejecucion de `dart format --output=none --set-exit-if-changed`.
- [x] Ejecucion de `flutter analyze --no-fatal-infos`.
- [x] Ejecucion de `flutter test test/features/universal_importer/ test/core/domain/theory/`.
- [x] Validacion sin emojis en codigo, comentarios, tests, docs ni mensajes de commit.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base en `origin/qa` (`08d3832`).
- **Mitigacion Inmediata:** Reversion de los commits en la rama `audit2/p5/us-5-3-exportador-midi-estable-con-ligaduras-dinamica` o restauracion puntual de `canonical_midi_exporter.dart` mediante `git revert`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md).
- [x] Cero emojis en todo el cambio.
- [x] Pruebas unitarias pasando al 100% en `test/features/universal_importer/` y `test/core/domain/theory/`.
- [x] `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos` sin errores.
- [x] Documentacion tecnica, plan, ADR 0245 y caso de uso 230 completos.
