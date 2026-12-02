# ADR 0245: Exportador MIDI Estable con Ordenacion Determinista, Ligaduras, Dinamica, Modo y TempoMap

- **Estado:** `Aprobado`
- **Fecha:** `2026-12-02`
- **Contexto:** `CanonicalMidiExporter` presentaba ordenacion inestable en eventos simultaneos (`NoteOn` antes de `ProgramChange` o `NoteOff`), ignoraba ligaduras (`isTied`/`tieStart`/`tieStop`) causando re-articulaciones, fijaba `velocity = 96` y modo mayor (`0x00`) en `0x59`, ubicaba `EndOfTrack` en el tick de la ultima nota en lugar del final metrico del compas, y sobrescribia `score.tempoMap` cuando el caller omitia `bpm`. Ademas debe garantizarse el rechazo explicito de alturas invalidas sin fallback a `C4`.
- **Decision:**
  1. Estructurar `_MidiEvent` con prioridad explicita (`meta < programChange < noteOff < noteOn < endOfTrack`) e indice original de insercion (`originalIndex`) para garantizar ordenacion total determinista y estable.
  2. Pre-procesar las notas por pista/flujo en spans cronologicos ordenados y fusionar cadenas ligadas (`tieStart`/`isTied` y `tieStop`) agrupadas por `(staff, voice, midiPitch)` en un unico par `NoteOn -> NoteOff`.
  3. Mantener validacion estricta de alturas mediante `PitchConverter.noteNameToMidi`, lanzando `FormatException` (`InvalidPitchFormatException`) ante nombres invalidos.
  4. Extender de forma retrocompatible `HierarchicalNote` (`tieStop`, `velocity`, `dynamicMarking`) y `MeasureEntity` (`keyMode`) para transportar expresividad y modalidad sin romper consumidores existentes, y anadir `exportFullSong(FullSongScore)` para soporte directo del modelo teorico completo.
  5. Mapear el byte de modo del meta evento `0xFF 0x59` segun `KeyMode` (`0x00` mayor, `0x01` menor), alinear `0xFF 0x2F 0x00` al tick exacto de cierre del ultimo compas en todas las pistas, y emitir todos los eventos de `TempoMap` usando `TempoEvent.microsecondsPerQuarter` (con muestreo para `TempoCurveType.linear`) sin descartar `score.tempoMap` cuando `bpm` sea omitido (`int? bpm`).
- **Consecuencias:**
  - Salida binaria SMF 0 y SMF 1 reproducible bit a bit, valida en DAWs y reproductores estandar.
  - Retrocompatibilidad total con llamadas existentes a `CanonicalMidiExporter.exportScore` y `exportToMidi`.
  - Cobertura de los hallazgos `TH-15`, `TH-16`, `TH-17` y `TH-18` de la Auditoria Forense v2.
