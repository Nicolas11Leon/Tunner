# Especificacion Tecnica: Importador MIDI Multipista con Tempo Map, Percusion y Tresillos (A2-US-5.4)

- **ID del Documento:** `DOC-IMPORTER-2026-A2US54`
- **Titulo Oficial:** Especificacion del Decodificador Standard MIDI File Multipista con Tempo Map, Percusion GM, Ligaduras de Compas, Armadura Contextual y Cuantizacion PPQ 960 con Tresillos
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5 (Epica P5 - Formatos de Intercambio y Notacion Profesional)`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner`

---

## 1. Resumen Ejecutivo

La presente especificacion define la arquitectura y los algoritmos del importador Standard MIDI File (`MidiScoreParser`) para resolver integramente los defectos de ingesta MIDI detectados en la auditoria v2 (`TH-19` a `TH-25`). El decodificador transforma archivos binarios SMF Format 0 y Format 1 en una representacion musical canonica multipista y multifuncional sobre la rejilla temporal `PPQ = 960`, conservando multiples eventos de tempo (`TempoMap`), armaduras de clave (`0x59`), emparejamiento FIFO por `(canal, pitch)`, partes independientes con aislamiento de percusion General MIDI (canal 9 / MIDI 10), division exacta de notas que cruzan barras de compas mediante ligaduras (`tieStart`/`tieStop`), cuantizacion de tresillos y decodificacion UTF-8 sin mojibake en todo el espectro MIDI `0..127` (octavas `-1..9`).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
La implementacion previa de `MidiScoreParser` presentaba siete limitaciones estructurales:
1. Sobrescribia un unico entero `bpm` global con el ultimo meta evento `FF 51 03` (`TH-19`), destruyendo los cambios de tempo.
2. Indexaba notas activas unicamente por `pitch` en un mapa plano (`TH-20`), provocando colisiones entre canales/pistas y perdida de notas solapadas.
3. Colapsaba todas las pistas y canales en voz 1 y pentagrama 1, interpretando el canal 9 de percusion como notas melodicas graves (`TH-21`).
4. Truncaba cualquier nota cuya duracion superase el limite del compas actual en lugar de dividirla con ligaduras (`TH-22`).
5. Ignoraba el meta evento `0x59` (armadura) y deletreaba toda alteracion con plantilla fija de sostenidos (`TH-23`).
6. Cuantizaba estrictamente a 4 ticks por negra (semicorcheas), destruyendo tresillos de corcheas y negras (`TH-24`).
7. Decodificaba meta eventos de texto con `String.fromCharCodes` (generando mojibake UTF-8) y restringia el rango de octavas (`TH-25`).

### 2.2 Fundamento Teorico y Formulas Matematicas

1. **Conversion de Ticks MIDI a Rejilla Canonica `PPQ = 960`:**
   Dado un divisor de cabecera `ppq_src > 0` (`PPQ = 960 = 2^6 * 3 * 5`):
   $$\tau_{960} = \text{round}\left(\frac{\tau_{\text{midi}} \cdot 960}{\text{ppq}_{\text{src}}}\right)$$
   Esta resolucion permite representar de forma entera exacta:
   - Negra: `960` ticks
   - Corchea: `480` ticks
   - Tresillo de negra: `640` ticks ($\frac{2}{3} \cdot 960$)
   - Tresillo de corchea: `320` ticks ($\frac{1}{3} \cdot 960$)
   - Tresillo de semicorchea: `160` ticks ($\frac{1}{6} \cdot 960$)
   - Quintillo de semicorchea: `192` ticks ($\frac{1}{5} \cdot 960$)
   - Semicorchea: `240` ticks, fusa: `120` ticks, semifusa: `60` ticks.

2. **Conversion de Tempo MIDI `FF 51 03`:**
   Dado el entero de 24 bits sin signo $u = (b_0 \ll 16) \mid (b_1 \ll 8) \mid b_2$ en microsegundos por negra:
   $$\text{BPM}_{\text{quarter}} = \frac{60\,000\,000}{u}$$
   Cada cambio en $\tau_{960}$ produce un `TempoEvent(tick: tau_960, bpm: BPM_quarter)` dentro de `TempoMap`.

3. **Armadura de Clave `FF 59 02` y Deletreo Tonal:**
   El byte `sf` se interpreta como entero con signo de 8 bits en `[-7, +7]` ($\text{sf}_{\text{signed}} = \text{sf} \ge 128 ? \text{sf} - 256 : \text{sf}$) y `mi` en `{0: major, 1: minor}`. La tonalidad `Key.fromFifths(sf, mode)` deletrea cada nota MIDI $m \in [0, 127]$ mediante `SpelledPitch` cubriendo octavas cientificas `[-1, 9]`:
   $$\text{midi} = (\text{octave} + 1) \cdot 12 + s(\text{step}) + \text{alter}$$

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Tempo Map):** Todos los meta eventos `FF 51 03` se registran en `TempoMap` ordenados por tick PPQ 960; `baseBpm` corresponde al tempo vigente en `tick = 0`.
- **REQ-02 (Emparejamiento FIFO):** Las notas activas se indexan por `(trackIndex, channel, pitch)` mediante cola FIFO (`Queue`), evitando colisiones entre canales/pistas y soportando `0x80` y `0x90 vel=0`.
- **REQ-03 (Partes y Percusion GM):** Cada `(trackIndex, channel)` con eventos genera una `Part` independiente. El canal 9 (MIDI 10) se marca con `isPercussion: true`, clave de percusion (`ClefType.percussion`) e identificacion de instrumento mediante `GmPercussionMap`, sin conversion a alturas cromaticas.
- **REQ-04 (Division en Barra de Compas):** Toda nota que cruce uno o mas limites de compas se segmenta exactamente en cada frontera asignando `tieStart` y `tieStop` (`NoteTie`) sin truncar la cola.
- **REQ-05 (Armadura `0x59` y Deletreo):** La lectura de `FF 59 02` alimenta `KeyMap`, `MeasureEntity.keySignatureFifths` y el deletreo contextual via `Key` y `SpelledPitch`.
- **REQ-06 (Cuantizacion PPQ 960 y Tresillos):** Los onsets y duraciones en PPQ 960 preservan subdivisiones binarias, tresillos (`320`, `640`, `160`, `80`) y quintillos (`192`), mapeando duraciones a `MusicalDuration` con `TupletRatio.triplet` cuando corresponde.
- **REQ-07 (UTF-8 Seguro y Rango `0..127`):** Todos los meta eventos de texto (`0x01..0x05`) se decodifican con `utf8.decode(..., allowMalformed: true)` eliminando padding nulo, y las notas cromaticas soportan el rango completo MIDI `0..127` (octavas `-1..9`).

### 3.2 Casos de Borde y Condiciones de Error
- Cabeceras con `rawDivision == 0` o formato SMPTE (`bit 15 == 1`) recurren de forma segura a `ppq = 480` sin division por cero.
- Eventos `NoteOff` huerfanos (sin `NoteOn` previo) se descartan sin error.
- Eventos `NoteOn` sin `NoteOff` al alcanzar el final de la pista (`MTrk`) se cierran al tick final si su duracion es positiva (emitiendo advertencia en `ParsedScoreResult.warnings`) o se descartan si tienen duracion nula.
- Archivos menores de 14 bytes o sin firma `MThd` lanzan `FormatException`.
- En extremos `midi = 0` o `midi = 127` bajo armaduras extremas (como `Cb` o `C#`), si el deletreo enarmónico saliese de `[0, 127]`, se resuelve con `SpelledPitch.fromMidi` preservando la altura MIDI exacta.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/features/universal_importer/domain/` y `lib/core/domain/theory/`)
- `Part` (`lib/core/domain/theory/part.dart`): Incorpora el atributo booleano opcional `isPercussion` (por defecto `false`) preservado en `toJson`/`fromJson`.
- `MidiImportedNote` y `MidiImportedPart` (`lib/features/universal_importer/domain/midi_multitrack_models.dart`): Entidades inmutables Pure Dart para representar notas segmentadas con `tieStart`/`tieStop`, `SpelledPitch?`, `percussionInstrumentName`, `MusicalDuration` en PPQ 960 y metadatos de pista/canal.
- `ParsedScoreResult` (`lib/features/universal_importer/domain/parsed_score_result_entity.dart`): Expone `fullSongScore`, `ppq960Score` y `midiParts` manteniendo retrocompatibilidad total con `package`.

### 4.2 Capa de Infraestructura / Datos (`lib/features/universal_importer/data/midi_score_parser.dart`)
- Decodificador binario en dos fases:
  1. Lectura lineal de chunks `MThd` y `MTrk` extrayendo eventos de tiempo, armadura, metrica, texto UTF-8, program change, bank select y pares `NoteOn`/`NoteOff` FIFO.
  2. Construccion de linea temporal de compases en PPQ 960, cuantizacion con soporte de tresillos, segmentacion con ligaduras inter-compas, deletreo tonal y proyeccion hacia `FullSongScore`, `HierarchicalScore` PPQ 960, `stemScores` y `HierarchicalScore` compatible para renderizado legacy.

### 4.3 Capa de Presentacion
- Sin cambios directos; los ViewModels y vistas existentes consumen `ParsedScoreResult.package` de forma transparente mientras los modulos avanzados acceden a `fullSongScore`, `ppq960Score` y `midiParts`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad Temporal:** Lineal en el numero de eventos MIDI de entrada mas ordenacion $O(N \log N)$ de eventos por pista/compas.
- **Consumo de CPU:** Cero bucles de espera activa (`busy-waiting`).
- **Consumo de Memoria:** Estructuras acotadas al tamano del archivo MIDI de entrada; liberacion inmediata de colas temporales al finalizar `parseScoreData`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Pruebas unitarias dedicadas en `test/features/universal_importer/a2_us_5_4_multitrack_midi_importer_test.dart` verificando los 7 requerimientos funcionales.
- [x] Pruebas de regresion sobre `test/features/universal_importer/` y `test/core/domain/theory/`.
- [x] Verificacion de formato (`dart format --output=none --set-exit-if-changed`) y analisis estatico (`flutter analyze --no-fatal-infos`).

---

## 7. Referencias Tecnicas y Bibliografia

1. *Standard MIDI-File Format Spec 1.1 - MIDI Manufacturers Association.*
2. *General MIDI System Level 1 Percussion Key Map (Channel 10 / 0-indexed Channel 9).*
3. *Especificacion de Dominio Tunner: `lib/core/domain/theory/` (PPQ 960, TempoMap, Key, SpelledPitch, FullSongScore).*
