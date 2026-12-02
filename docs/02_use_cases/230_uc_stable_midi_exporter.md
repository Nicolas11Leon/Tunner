# Caso de Uso 230: Exportador MIDI Estable con Ligaduras, Dinamica y Tempo Map

## 1. Identificacion y Resumen
- **ID:** `UC-230`
- **Titulo:** Exportacion Determinista de Partituras a Standard MIDI File (SMF 0 / SMF 1) con Ligaduras, Dinamica, Modo y TempoMap
- **Fase Asociada:** Fase 5 (Formatos de Intercambio y Notacion Profesional - A2-US-5.3 / `#352`)
- **Autor / Mantenedor:** Equipo de Ingenieria Tunner

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Actor["Musico / Editor / MCP / Pipeline"] --> ExportScore["Exportar HierarchicalScore o SongPackage a SMF"]
    Actor --> ExportFull["Exportar FullSongScore a SMF"]
    ExportScore --> ValidatePitch["Validar alturas con PitchConverter (sin fallback a C4)"]
    ExportFull --> ValidatePitch
    ExportScore --> MergeTies["Fusionar cadenas de ligaduras (tieStart / tieStop)"]
    ExportFull --> MergeTies
    ExportScore --> MapExpressive["Resolver velocity dinamica, KeyMode (0x59) y TempoMap (0x51)"]
    ExportFull --> MapExpressive
    MergeTies --> SortEvents["Ordenar eventos deterministicamente (meta < PC < NoteOff < NoteOn)"]
    MapExpressive --> SortEvents
    SortEvents --> AlignEOT["Alinear EndOfTrack (FF 2F 00) al final exacto del compas"]
    AlignEOT --> BinarySMF["Emitir bytes MThd / MTrk (Uint8List)"]
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Caller as Cliente / Editor / Test
    participant Exporter as CanonicalMidiExporter
    participant Codec as PitchConverter
    participant Merger as Fusionador de Ligaduras
    participant Sorter as Serializador MTrk

    Caller->>Exporter: exportScore(score) / exportFullSong(song)
    Exporter->>Exporter: Determinar PPQ (480 v1 / 960 v2) y fin exacto de compases
    Exporter->>Exporter: Emitir Meta Eventos (TrackName, TempoMap 0x51, TimeSig 0x58, KeySig+Mode 0x59)
    Exporter->>Exporter: Emitir ProgramChange (0xC0 | ch)
    loop Por cada nota no-silencio
        Exporter->>Codec: noteNameToMidi(noteName)
        alt Nombre invalido
            Codec-->>Caller: throw FormatException
        else Nombre valido
            Codec-->>Exporter: midiPitch [0..127]
            Exporter->>Exporter: Resolver velocity dinamica [1..127]
        end
    end
    Exporter->>Merger: Agrupar y fusionar ligaduras por (staff, voice, midiPitch)
    Merger-->>Exporter: Spans unificados (1 NoteOn -> 1 NoteOff por cadena)
    Exporter->>Sorter: Ordenar por (tick, priority, originalIndex)
    Sorter->>Sorter: Insertar EndOfTrack (FF 2F 00) en max(totalMeasureTicks, lastTick)
    Sorter-->>Caller: Uint8List SMF binario valido
```

---

## 4. Precondiciones, Flujo Principal y Excepciones

### 4.1 Precondiciones
- La partitura contiene metadatos metricos (`TimeSignature`) y notas en `HierarchicalScore` (`schemaVersion` 1 o 2) o en `FullSongScore`.
- Las notas no-silencio poseen nombres parseables por `PitchConverter` (`SpelledPitch`) o instancias `SpelledPitch` validas.

### 4.2 Flujo Principal
1. El cliente invoca `exportScore`, `exportToMidi` o `exportFullSong` sobre `CanonicalMidiExporter`.
2. El exportador calcula la resolucion `targetPpq` (`480` para legacy v1, `960` para v2 / `FullSongScore`) y el tick de cierre exacto sumando la duracion metrica de todos los compases.
3. Genera los meta eventos globales: nombre de pista (`0x03`), todos los cambios de `TempoMap` (`0x51`), metricas (`0x58`) y armaduras con modo mayor/menor (`0x59`).
4. Convierte las notas de cada flujo `(staff, voice)` o `Part` validando estrictamente las alturas, resolviendo su `velocity` real y fusionando cadenas ligadas consecutivas (`tieStart`/`isTied` -> `tieStop`) en un unico par `NoteOn` -> `NoteOff`.
5. Ordena todos los eventos de cada pista por `(absoluteTick, priority, originalIndex)` con prioridad estricta `meta < ProgramChange < NoteOff < NoteOn < EndOfTrack`.
6. Añade `0xFF 0x2F 0x00` alineado al fin exacto del ultimo compas y ensambla los chunks `MThd` y `MTrk`.

### 4.3 Flujos Alternativos y de Error
- **Nombre de nota invalido (ej. `"XYZ"`, `"Q4"`, `"C10"`):** Se lanza `FormatException` (`InvalidPitchFormatException`) o `ArgumentError` inmediatamente; nunca se sustituye por `C4`.
- **Compases vacios o con silencios finales:** No se emiten `NoteOn`/`NoteOff` para los silencios, pero el `EndOfTrack` permanece alineado al tick final exacto del compas.
- **Ligadura abierta sin continuacion al final de la obra:** Se cierra en el `endTick` propio de la nota sin perdida de evento ni notas colgadas.
