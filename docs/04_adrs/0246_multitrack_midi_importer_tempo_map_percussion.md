# ADR 0246: Importador MIDI Multipista con Tempo Map, Percusion GM, Ligaduras de Compas y Cuantizacion PPQ 960

## Estado
Aprobado

## Contexto
El decodificador `MidiScoreParser` presentaba defectos estructurales detectados en la auditoria v2 (`TH-19` a `TH-25`): colapso de multiples pistas y canales en una sola voz, interpretacion del canal 9 de percusion como notas melodicas, perdida del mapa de tempo al sobrescribir un unico BPM global, colision de `NoteOn`/`NoteOff` indexados solo por pitch, truncamiento de notas en barras de compas sin ligaduras, omision del meta evento `0x59` (armadura), cuantizacion exclusiva a semicorcheas destruyendo tresillos, mojibake en nombres de pista no ASCII y recorte de octavas extremas. Al mismo tiempo, la suite existente (`midi_score_parser_test.dart`, `us_4_2_polyphonic_parsers_test.dart`, `RealSheetMusicPainter` y `notation_roundtrip_corpus_test.dart`) espera retrocompatibilidad en `SongPackage.score`.

## Decision
1. **Separacion Dual Retrocompatible en `ParsedScoreResult`:** `MidiScoreParser` construye un modelo canonico multipista completo sobre `PPQ = 960` expuesto en `ParsedScoreResult.fullSongScore` (`FullSongScore`), `ParsedScoreResult.ppq960Score` (`HierarchicalScore` v2 a 960 PPQ), `ParsedScoreResult.midiParts` (`List<MidiImportedPart>`) y `SongPackage.stemScores`, manteniendo `SongPackage.score` proyectado de forma retrocompatible con `TempoMap`, `KeyMap`, `keySignatureFifths`, ligaduras de compas y deletreo contextual.
2. **Emparejamiento FIFO por `(trackIndex, channel, pitch)`:** Se sustituye el mapa plano por colas FIFO independientes por pista, canal y altura, soportando `0x80` y `0x90 vel=0` e ignorando `NoteOff` huerfanos sin colisiones entre pistas ni canales.
3. **Aislamiento de Percusion en Canal 9 (MIDI 10):** Cada combinacion `(trackIndex, channel)` genera una `Part` independiente; el canal 9 se marca con `isPercussion: true` (agregado de forma retrocompatible a `Part` y a `MidiImportedPart`) y mapea cada nota mediante `GmPercussionMap` sin asignarle `SpelledPitch` cromatico ni mezclarlo con los pentagramas melodicos de `SongPackage.score`.
4. **Cuantizacion PPQ 960 con Tresillos y Ligaduras Inter-Compas:** La cuantizacion en PPQ 960 alinea onsets y duraciones sobre la union de rejillas binarias, de tresillos (`80/160/320/640/1280` ticks) y quintillos (`192` ticks), segmentando cualquier nota que cruce fronteras de compas con `tieStart`/`tieStop` (`NoteTie`) sin truncar la cola.
5. **Meta Eventos `0x51`, `0x58`, `0x59` y UTF-8 Seguro:** Todos los eventos `FF 51 03` alimentan `TempoMap`, `FF 59 02` alimenta `KeyMap` y el deletreo tonal via `Key.fromFifths` + `SpelledPitch` en todo el rango MIDI `0..127` (octavas `-1..9`), y todos los textos meta se decodifican con `utf8.decode(..., allowMalformed: true)`.
6. **Aislamiento de `canonical_midi_exporter.dart`:** No se modifica `canonical_midi_exporter.dart` para evitar conflictos de integracion con la historia #352.

## Consecuencias
- Eliminacion completa de los defectos `TH-19` a `TH-25` en la importacion MIDI multipista offline.
- Cero regresiones en los consumidores legacy de `SongPackage.score` y disponibilidad inmediata de la partitura completa `FullSongScore` y `PPQ = 960` para sintesis, edicion y analisis armonico.
- Incremento controlado de campos opcionales en `ParsedScoreResult` y `Part` totalmente retrocompatibles.
