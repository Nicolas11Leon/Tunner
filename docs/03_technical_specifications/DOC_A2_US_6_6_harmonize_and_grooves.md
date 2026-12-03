# Especificación Técnica: Armonización, Generación de Grooves y Stems Exportables

## Metadatos del Documento

- **ID del Documento:** `DOC-MCP-2026-66`
- **Título Oficial:** `Especificación de Armonización Algorítmica, Generación de Grooves y Fusión de Stems en ScoreSession`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define los contratos de dominio, algoritmos musicales y herramientas MCP necesarias para resolver la historia **A2-US-6.6 (#364)**: dotar a Tunner de armonización polifónica con reglas reales de conducción de voces (`tunner_harmonize`), generación idiomática de bajo y batería en canal MIDI 10 (`tunner_groove_generate`), y fusión de los stems generados por `SongDecomposerService` en partes reales exportables dentro de `ScoreSession`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. **Stems aislados:** `SongDecomposerService.decomposeCustomScore` generaba `stemScores` fuera de `package.score`, por lo que `tunner_export_midi`, `tunner_export_musicxml`, `tunner_export_abc` y `tunner_export_pdf` solo exportaban la melodía principal de un pentagrama.
2. **Ausencia de conducción de voces:** No existía generación SATB ni acompañamientos pianísticos/bajo con control de paralelismos, resolución de sensible o tesituras.
3. **Ausencia de grooves y canal 10:** `CanonicalMidiExporter._exportSmfFormat1` evitaba sistemáticamente el canal 9 (MIDI 10), impidiendo exportar pistas de batería General MIDI reales.

### 2.2 Fundamento Teórico / Físico / Musical
- **Conducción de voces SATB:**
  - Rangos MIDI válidos: Soprano $[60, 81]$ ($C_4$–$A_5$), Alto $[53, 76]$ ($F_3$–$E_5$), Tenor $[48, 69]$ ($C_3$–$A_4$), Bajo $[40, 64]$ ($E_2$–$E_4$).
  - Restricción de espaciado: $B \le T \le A \le S$, con $|S - A| \le 12$ y $|A - T| \le 12$ semitonos.
  - Prohibición de paralelismos: Para todo par de voces $(i, j)$ entre dos acordes consecutivos, si $(\Delta p_i > 0 \land \Delta p_j > 0)$ o $(\Delta p_i < 0 \land \Delta p_j < 0)$, se penaliza fuertemente cuando $(p_i - p_j) \bmod 12 \equiv 7$ (quinta paralela) o $(p_i - p_j) \bmod 12 \equiv 0$ (octava/unísono paralelo) en ambos instantes.
  - Resolución de sensible: En progresiones $V \to I$ o $vii^\circ \to I$, la sensible (grado 7 de la escala, $11$ semitonos sobre la tónica) resuelve ascendentemente por semitono ($\Delta p = +1$) hacia la tónica.
- **Estándar General MIDI Percusión (Canal 10 / 0-based `9`):**
  - Mapeo canónico mediante `GmPercussionMap`: Kick (`36` / `C2`), Side Stick (`37` / `C#2`), Snare (`38` / `D2`), Closed Hi-Hat (`42` / `F#2`), Pedal Hi-Hat (`44` / `G#2`), Open Hi-Hat (`46` / `A#2`), Ride (`51` / `D#3`).

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (`tunner_harmonize`):** Acepta `style` en `{chorale, block, alberti, waltz, arpeggio, bass}`, progresión opcional `chords`, `sourcePartId`/`sourceStaff`, y `applyToScore` (por defecto `true`). Genera las voces correspondientes en `ScoreSession` respetando conducción de voces y devuelve métricas de validación (`parallelFifthsCount`, `parallelOctavesCount`, `leadingToneResolutions`, `rangeViolations`).
- **REQ-02 (`tunner_groove_generate`):** Acepta `style` en `{root_fifth, walking, rock_8, bossa, waltz}`, `chords` opcionales, `measureCount` opcional, `includeBass` y `includeDrums`. Añade/actualiza partes reales de bajo y batería en `ScoreSession`, marcando la batería con `isPercussion: true` y `midiChannel: 10`.
- **REQ-03 (Fusión de Stems):** `SongDecomposerService.mergeStemsIntoScore(SongPackage)` combina todos los stems en un `HierarchicalScore` multi-pentagrama exportable. `tunner_song_decompose` lo aplica por defecto en `ScoreSession`.
- **REQ-04 (Exportación Canal 10):** `CanonicalMidiExporter` emite los eventos de cualquier pista de percusión en el canal `9` (MIDI 10) en SMF Format 1.
- **REQ-05 (Perfiles MCP):** Ambas herramientas se registran tanto en `all` como en `--toolset=composition`.

### 3.2 Casos de Borde y Condiciones de Error
- Estilo inválido en `tunner_harmonize` o `tunner_groove_generate`: rechazo estricto con error MCP sin fallback silencioso.
- Ausencia de partitura activa en `ScoreSession` cuando no se proveen `chords` ni `measureCount`: retorno de error descriptivo.
- Cifrado de acorde malformado: rechazo explícito con `McpToolResult.error`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `lib/features/harmony_chords/domain/harmonization_engine.dart`: Motor puro Dart para armonización y puntuación de conducción de voces.
- `lib/features/harmony_chords/domain/groove_generator_engine.dart`: Motor puro Dart para generación de líneas de bajo y patrones de batería GM.
- `lib/features/song_library/domain/song_decomposer_service.dart`: Método `mergeStemsIntoScore(SongPackage)`.
- `lib/features/mixer/domain/mixer_track_entity.dart`: Campos opcionales `midiChannel` e `isPercussion` en `AudioTrack`.
- `lib/features/universal_importer/domain/canonical_midi_exporter.dart`: Soporte `percussionStaves` en `exportScore` / `_exportSmfFormat1`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- `lib/mcp/modules/notation_editor_mcp_module.dart`: Registro y handlers de `tunner_harmonize` y `tunner_groove_generate`, y paso de `percussionStaves` en `_handleExportMidi`.
- `lib/mcp/modules/project_library_mcp_module.dart`: Fusión de stems en `_handleSongDecompose`.

### 4.3 Capa de Presentación (Presentation Layer)
- No aplica (herramientas headless MCP y dominio puro Dart).

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** $< 15\text{ ms}$ para armonización de 8–32 compases en Dart puro.
- **Consumo de CPU:** Ejecución determinista $O(M \cdot K^2)$ sin bucles de espera activa.
- **Consumo de Memoria:** Sin retención de estado mutable global fuera de `ScoreSession`.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Prueba de reproducción de defectos previa a la implementación (`test/mcp/a2_us_6_6_harmonize_and_grooves_test.dart`).
- [x] Verificación de todos los estilos de `tunner_harmonize` y reglas de conducción de voces.
- [x] Verificación de todos los estilos de `tunner_groove_generate` y exportación MIDI en canal 10 (`0x99`).
- [x] Verificación de fusión de stems de `tunner_song_decompose` y exportación multi-parte.
- [x] Regresión de `a2_us_6_5_composition_toolset_test.dart`, `mcp_notation_modules_test.dart` y `tunner_mcp_server_e2e_test.dart`.

---

## 7. Referencias Técnicas y Bibliografía

1. *Standard MIDI-File Format Spec. 1.1 — MIDI Manufacturers Association.*
2. *General MIDI Level 1 Percussion Key Map.*
3. *Gradus ad Parnassum / Reglas Clásicas de Conducción de Voces SATB.*
