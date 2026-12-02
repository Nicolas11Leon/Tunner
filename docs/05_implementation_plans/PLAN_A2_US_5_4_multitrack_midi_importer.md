# Plan de Implementacion: Importador MIDI Multipista con Tempo Map, Percusion y Tresillos (A2-US-5.4)

- **ID del Plan:** `PLAN-IMPORTER-2026-A2US54`
- **Titulo de la Implementacion:** Importador MIDI Multipista con Tempo Map Completo, Emparejamiento FIFO `(canal, pitch)`, Separacion de Percusion GM, Ligaduras de Compas, Armadura `0x59`, Cuantizacion PPQ 960 con Tresillos y UTF-8 Seguro
- **Fase del Proyecto:** `Fase 5 (Epica P5 - Formatos de Intercambio y Notacion Profesional)`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0246_multitrack_midi_importer_tempo_map_percussion.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_4_multitrack_midi_importer.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Refactorizar `MidiScoreParser` y el modelo de resultado en `lib/features/universal_importer/` para eliminar los defectos criticos de ingesta MIDI (`TH-19` a `TH-25`): preservar todos los cambios de tempo (`FF 51 03`) en `TempoMap`, emparejar `NoteOn`/`NoteOff` por `(trackIndex, channel, pitch)` en orden FIFO, generar una `Part` independiente por pista/canal aislando la percusion del canal 9 (`isPercussion: true` + `GmPercussionMap`), dividir notas que cruzan barra de compas con ligaduras (`tieStart`/`tieStop`) sin truncar colas, leer meta eventos `0x59` para deletreo tonal contextual con `Key` y `SpelledPitch`, cuantizar sobre `PPQ = 960` con soporte de tresillos, decodificar texto/nombres de pista en UTF-8 seguro y cubrir el rango completo MIDI `0..127` (octavas `-1..9`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Actualizacion de `lib/features/universal_importer/data/midi_score_parser.dart`.
  - Creacion de modelos de dominio puros para importacion MIDI multipista en `lib/features/universal_importer/domain/midi_multitrack_models.dart`.
  - Ampliacion retrocompatible de `lib/features/universal_importer/domain/parsed_score_result_entity.dart` para exponer `fullSongScore`, `ppq960Score` y `midiParts`.
  - Soporte explicito de `isPercussion` en `lib/core/domain/theory/part.dart`.
  - Suite de pruebas unitarias e integracion en `test/features/universal_importer/a2_us_5_4_multitrack_midi_importer_test.dart`.
  - Documentacion tecnica, plan, ADR 0246 y caso de uso 231.
- **Excluido (Out-of-Scope):**
  - Modificacion de `lib/features/universal_importer/domain/canonical_midi_exporter.dart` (asignado a #352 / A2-US-5.3).
  - Modificacion de `AbcScoreParser` o `MusicXmlScoreParser`.
  - Cambios en `RealSheetMusicPainter` o en la interfaz grafica.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (Pure Dart para logica de parsing y teoria).
  - Flutter SDK: Canal estable LTS.
  - Dependencias externas nuevas: Ninguna (`dart:typed_data`, `dart:convert`, `dart:collection` y `lib/core/domain/theory/`).
- **Riesgo Tecnologico:**
  - Introduce dependencias nativas o FFI: No.
  - Afecta el rendimiento del bucle principal de Flutter: No; el parser es secuencial $O(N \log N)$ sobre eventos binarios en memoria sin busy-waiting.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Especificacion y Casos de Uso
- [x] Redactar plan de implementacion, especificacion tecnica, ADR 0246 y caso de uso 231.

### Paso 2: Escritura de Pruebas (TDD Red Phase)
- [ ] Crear `test/features/universal_importer/a2_us_5_4_multitrack_midi_importer_test.dart` cubriendo tempo map, FIFO `(canal, pitch)`, partes independientes y percusion GM, division con ligaduras en barra de compas, meta `0x59` con `Key`/`SpelledPitch`, tresillos sobre PPQ 960, UTF-8 sin mojibake y octavas `-1..9`.

### Paso 3: Capa de Dominio (`lib/features/universal_importer/domain/` y `Part`)
- [ ] Agregar `isPercussion` retrocompatible a `Part` en `lib/core/domain/theory/part.dart`.
- [ ] Crear `lib/features/universal_importer/domain/midi_multitrack_models.dart` con `MidiImportedNote` y `MidiImportedPart`.
- [ ] Ampliar `ParsedScoreResult` con `fullSongScore`, `ppq960Score` y `midiParts` opcionales.

### Paso 4: Capa de Infraestructura / Datos (`MidiScoreParser`)
- [ ] Implementar decodificacion UTF-8 segura para meta eventos de texto (`0x01..0x05`).
- [ ] Implementar captura completa de `FF 51 03` en `TempoMap` y `FF 59 02` en `KeyMap` y `FF 58 04` en linea de compases.
- [ ] Implementar emparejamiento FIFO por `(trackIndex, channel, pitch)` con soporte de Running Status, `NoteOn vel=0` y cierre seguro al fin de pista.
- [ ] Implementar cuantizacion PPQ 960 con soporte de tresillos, division de notas en barras de compas con `tieStart`/`tieStop`, deletreo tonal por `Key`/`SpelledPitch` en rango `0..127` (`-1..9`) y separacion de percusion en canal 9 via `GmPercussionMap`.
- [ ] Preservar compatibilidad con la proyeccion `HierarchicalScore` existente para consumidores legacy.

### Paso 5: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test test/features/universal_importer/ test/core/domain/theory/`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` (`08d3832`).
- **Mitigacion Inmediata:** Reversion de los commits en la rama `audit2/p5/us-5-4-importador-midi-multipista-con-tempo-map`; los campos anadidos a `ParsedScoreResult` y `Part` son estrictamente opcionales con valores por defecto.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a las reglas de `AGENTS.md` (cero emojis, Pure Dart en dominio, sin magic numbers indocumentados).
- [ ] Cero busy-waiting loops.
- [ ] Pruebas unitarias pasando al 100% sin regresiones en suites existentes.
- [ ] Documentacion tecnica, plan, caso de uso y ADR 0246 redactados.
