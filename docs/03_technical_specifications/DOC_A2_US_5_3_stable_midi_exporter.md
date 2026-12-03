# Documentacion Tecnica: Exportador MIDI Estable con Ligaduras, Dinamica y Tempo Map (A2-US-5.3)

---

## Metadatos del Documento

- **ID del Documento:** `DOC-IMPORTER-2026-53`
- **Titulo Oficial:** `Especificacion Tecnica del Exportador Standard MIDI File Estable (CanonicalMidiExporter)`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5 (Auditoria Integral v2 - Epica P5)`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner / Dominio Teoria y Formatos`

---

## 1. Resumen Ejecutivo (Executive Summary)

La historia **A2-US-5.3** (Issue `#352`, defectos `TH-15` a `TH-18`) estabiliza `CanonicalMidiExporter` en Pure Dart para producir archivos Standard MIDI File (SMF Format 0 y Format 1) deterministicos, conformes al estandar MIDI 1.0 y fieles a la intencion musical de la partitura.

La especificacion garantiza: ordenacion estable y determinista de eventos simultaneos (`meta < ProgramChange < NoteOff < NoteOn < EndOfTrack`), fusion continua de notas ligadas sin re-articulacion intermedia, validacion estricta de nombres de nota sin fallbacks silenciosos a `C4`, codificacion de velocity dinamica por nota, modo mayor/menor en meta eventos `0x59`, `EndOfTrack` (`0xFF 0x2F 0x00`) alineado al final metrico exacto del compas y exportacion integral del `TempoMap` (`0xFF 0x51 0x03`).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
La implementacion previa de `CanonicalMidiExporter` presentaba cuatro familias de defectos criticos detectados en auditoria:
1. **Ordenacion inestable en mismo tick (`TH-15`):** `List.sort` devolvia `0` para eventos no `NoteOff` en el mismo tick y anteponia `NoteOff` antes de `Meta` y `ProgramChange`. En arreglos mayores a 32 elementos, la ordenacion inestable podia ubicar `NoteOn` antes de `ProgramChange` o de eventos `Meta`, provocando ataques con timbre por defecto o conflictos de notas repetidas.
2. **Ligaduras ignoradas (`TH-16`):** El atributo `isTied` (y `tieStart`/`tieStop`) no se consolidaba, emitiendo multiples pares `NoteOn`/`NoteOff` para una misma nota sostenida.
3. **Validacion de altura (`TH-17`):** Cualquier camino con nombres de nota invalidos debe rechazar explicitamente mediante `FormatException` o `ArgumentError` sin sustituir silenciosamente por `C4` (MIDI 60).
4. **Perdida de expresividad, modo, fin de compas y tempo map (`TH-18`):**
   - `velocity` fija en `96` para todas las notas.
   - Meta evento `0x59` con byte de modo fijo en `0x00` (siempre mayor).
   - `EndOfTrack` ubicado en el tick de la ultima nota emitida en lugar del final exacto del ultimo compas (omitiendo silencios finales).
   - Parametro `bpm = 75` por defecto anulaba `score.tempoMap` cuando `score.baseBpm != 75`, y la derivacion de `usPerBeat` integraba un cuarto completo desde `tempoEv.tick`, distorsionando rampas lineales o tramos cortos.

### 2.2 Fundamento Teorico / Musical / Estandar MIDI 1.0
- **Prioridad canonica en mismo tick $\tau$:**
  $$\text{Meta } (0) < \text{ProgramChange } (1) < \text{NoteOff } (2) < \text{NoteOn } (3) < \text{EndOfTrack } (4)$$
  Con desempate estricto por indice original de insercion $i \in \mathbb{N}_0$.
- **Set Tempo (`0xFF 0x51 0x03`):**
  $$\mu\text{s/negra} = \text{round}\left(\frac{60\,000\,000}{B_{\text{quarter}}}\right) \in [1, \text{0xFFFFFF}]$$
  Para segmentos con `TempoCurveType.linear`, se discretiza la curva mediante `TempoMap.microsecondsPerQuarterAtTick(t)` a pasos regulares sin alterar eventos `TempoCurveType.step`.
- **Key Signature (`0xFF 0x59 0x02 sf mi`):**
  - `sf` $\in [-7, +7]$ en complemento a 2 de 8 bits (`fifths < 0 ? 256 + fifths : fifths`).
  - `mi` $= 0$ para modos mayores (`major`, `lydian`, `mixolydian`) y `mi` $= 1$ para modos menores (`minor`, `harmonicMinor`, `melodicMinor`, `dorian`, `phrygian`, `locrian`).
- **Mapeo dinamico a Velocity MIDI (`[1..127]`):**
  $$\text{pppp} \to 8,\; \text{ppp} \to 16,\; \text{pp} \to 32,\; \text{p} \to 48,\; \text{mp} \to 64,\; \text{mf} \to 80,\; \text{f} \to 96,\; \text{ff} \to 112,\; \text{fff} \to 127$$
  Nota: `NoteOn` con `velocity == 0` equivale a `NoteOff` en MIDI 1.0; por tanto toda nota sonante se restringe a `[1, 127]`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Ordenacion determinista):** Todos los eventos de pista se ordenan por `(absoluteTick, priority, originalIndex)`. Ningun `NoteOn` precede a un `Meta` o `ProgramChange` en el mismo tick, y ningun `NoteOn` precede a un `NoteOff` en el mismo tick.
- **REQ-02 (Fusion de ligaduras):** Notas consecutivas contiguas con igual `(staff, voice, midiPitch)` donde la nota abierta posee `tieStart` / `isTied == true` (y opcionalmente la siguiente posee `tieStop == true`) se fusionan en un unico par `NoteOn(startTick)` -> `NoteOff(endTickFinal)` preservando la velocity de ataque inicial.
- **REQ-03 (Rechazo estricto de alturas invalidas):** Nombres de nota no silenciosos invalidos lanzan `FormatException` (`InvalidPitchFormatException`) o `ArgumentError` mediante `PitchConverter.noteNameToMidi`.
- **REQ-04 (Velocity dinamica real):** Si la nota especifica `velocity`, se usa `velocity.clamp(1, 127)`. Si especifica `dynamic` (`pp`, `mf`, `ff`, etc.), se mapea al valor MIDI correspondiente. En ausencia de ambos, se usa `defaultVelocity` (`96`).
- **REQ-05 (Key Signature con modo):** El meta evento `0xFF 0x59 0x02` emite `fifths` y `modeByte` (`0x00` mayor / `0x01` menor) desde `score.keyMap` o desde `measure.keySignatureFifths` + `measure.keyMode`.
- **REQ-06 (End-Of-Track alineado al compas):** En Format 0 y en todas las pistas de Format 1, `0xFF 0x2F 0x00` se emite en `max(totalScoreMidiTicks, lastEventTick)`, respetando la duracion completa de silencios finales o compases vacios (asi como `anacrusis` si aplica).
- **REQ-07 (TempoMap completo):** Cuando `bpm` no se sobrescribe explicitamente o coincide con `score.baseBpm`, se exportan todos los eventos de `score.tempoMap` a sus ticks MIDI escalados. En `TempoCurveType.linear` se emiten puntos intermedios muestreados.
- **REQ-08 (Soporte `FullSongScore`):** Metodo `exportFullSong(FullSongScore song, ...)` que serializa `Part` (canal, `gmProgram`), `TheoryMeasure` y `ExpressiveNote` (`NoteTie`, `velocity`, `dynamic`, `pitch`).

### 3.2 Casos de Borde y Condiciones de Error
- **Partitura vacia (`measures.isEmpty`):** Emite `4/4`, `C major` y `EndOfTrack` en tick `0` (o en el ultimo tick de `tempoMap`/`keyMap` si existen).
- **Ligadura colgante (ultima nota con `isTied = true` sin continuacion) o `tieStop` huerfano:** Se cierra al final de la nota sin descartar eventos ni generar notas colgadas.
- **Nombres invalidos (`"XYZ"`, `"Q4"`, `"C10"`, `"C###4"`):** Propagan `FormatException` sin capturar ni sustituir por `C4`.
- **Silencios (`isRest: true`, `"--"`, `"rest"`, `""`):** No generan `NoteOn`/`NoteOff`, pero su duracion si contribuye a la longitud total del compas para el calculo de `EndOfTrack`.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)
- `lib/features/universal_importer/domain/canonical_midi_exporter.dart`:
  - Pure Dart (cero dependencias de Flutter UI o `dart:io`).
  - Enum interno `_MidiEventPriority` y clase `_MidiEvent` con `absoluteTick`, `priority`, `originalIndex`, `data`.
  - Estructura `_NoteSpan` para acumulacion y fusion determinista de ligaduras antes de emitir eventos `NoteOn`/`NoteOff`.
- `lib/features/sheet_music/domain/score_tree.dart`:
  - Campos opcionales retrocompatibles en `HierarchicalNote`: `tieStop`, `velocity`, `dynamicMarking` y getter `tieStart`.
  - Campo opcional retrocompatible en `MeasureEntity`: `keyMode`.
- `lib/features/sheet_music/domain/hierarchical_score_migrator.dart`:
  - Propagacion de `measure.keyMode` hacia `KeyMap`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad temporal:** $O(E \log E)$ donde $E$ es el numero de eventos MIDI de pista; ejecucion sub-milisegundo en partituras estandar.
- **Memoria:** Uso unico de `BytesBuilder(copy: false)` y listas de eventos acotadas sin copias redundantes ni bucles `while (true)`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Pruebas unitarias en `test/features/universal_importer/a2_us_5_3_stable_midi_exporter_test.dart` cubriendo los 7 criterios obligatorios.
- [x] Regresion de la suite `test/features/universal_importer/` y `test/core/domain/theory/`.
- [x] Verificacion estatica con `dart format` y `flutter analyze --no-fatal-infos`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Standard MIDI-File Format Spec. 1.1 - MIDI Manufacturers Association (MMA).*
2. *Especificacion de Teoria Musical Tunner (`lib/core/domain/theory/theory.dart`, ADR-0225, ADR-0226, ADR-0227, ADR-0231).*
3. *Auditoria Forense Integral v2 (`docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md`, hallazgos TH-15 a TH-18).*
