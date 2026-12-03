# Caso de Uso 231: Importador MIDI Multipista con Tempo Map, Percusion y Tresillos

## 1. Identificacion y Resumen
- **ID:** `UC-231`
- **Titulo:** Importacion Fiel de Archivos MIDI Multipista (SMF 0/1) con Tempo Map, Percusion GM, Ligaduras de Compas, Armadura y Tresillos PPQ 960
- **Fase Asociada:** Fase 5 (Epica P5 - Formatos de Intercambio y Notacion Profesional)
- **Autor / Mantenedor:** Equipo de Ingenieria Tunner

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    User["Musico / Sistema Importador"] --> ImportMidi["Importar Archivo MIDI (.mid / .midi)"]
    ImportMidi --> ParseMeta["Extraer TempoMap (0x51), Armaduras (0x59), Compas (0x58) y Textos UTF-8"]
    ImportMidi --> PairNotes["Emparejar NoteOn/NoteOff FIFO por (pista, canal, pitch)"]
    PairNotes --> SplitParts["Separar Partes por Pista/Canal y Percusion Canal 9 (GmPercussionMap)"]
    SplitParts --> Quantize960["Cuantizar sobre PPQ 960 (Binario, Tresillos y Quintillos)"]
    Quantize960 --> SplitBars["Dividir Notas en Barras de Compas con tieStart/tieStop"]
    SplitBars --> SpellKeys["Deletrear Alturas Contextuales con Key y SpelledPitch (-1..9)"]
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Caller as Cliente / ImporterService
    participant Parser as MidiScoreParser
    participant Tempo as TempoMap / KeyMap
    participant Theory as Key / SpelledPitch / GmPercussionMap
    participant Result as ParsedScoreResult

    Caller->>Parser: parseScoreData(bytes, fileName)
    Parser->>Parser: Validar cabecera MThd y leer pistas MTrk
    Parser->>Tempo: Registrar eventos FF 51 03, FF 58 04, FF 59 02 y textos UTF-8
    Parser->>Parser: Emparejar NoteOn/NoteOff en colas FIFO por (track, channel, pitch)
    Parser->>Parser: Cuantizar tiempos en PPQ 960 (con tresillos) y dividir en barras con ligaduras
    alt Canal 9 (Percusion MIDI 10)
        Parser->>Theory: GmPercussionMap.getName(midiPitch)
        Parser->>Parser: Crear Part con isPercussion=true sin pitch cromatico
    else Canal Melodico (0..8, 10..15)
        Parser->>Theory: Key.fromFifths(fifths, mode).spellMidi(midiPitch)
        Parser->>Parser: Crear Part melodica con SpelledPitch en octavas -1..9
    end
    Parser-->>Caller: ParsedScoreResult(package, fullSongScore, ppq960Score, midiParts)
```

---

## 4. Precondiciones, Flujo Principal y Excepciones

### 4.1 Precondiciones
- El arreglo de bytes proporcionado posee al menos 14 bytes con cabecera binaria `MThd` valida.
- Los modulos de dominio `TempoMap`, `Key`, `KeyMap`, `SpelledPitch`, `GmPercussionMap`, `Part` y `FullSongScore` estan disponibles en `lib/core/domain/theory/`.

### 4.2 Flujo Principal
1. El cliente invoca `MidiScoreParser.parseScoreData(bytes: bytes, fileName: fileName)`.
2. El decodificador valida la cabecera `MThd`, extrae formato, numero de pistas y PPQ origen.
3. Recorre secuencialmente cada bloque `MTrk` acumulando delta-times VLQ y respetando Running Status.
4. Captura todos los meta eventos `0x51` (tempo en microsegundos), `0x58` (metrica), `0x59` (armadura `sf`, `mi`) y textos `0x01..0x05` decodificados en UTF-8 seguro.
5. Empareja eventos `NoteOn` y `NoteOff` (incluyendo `NoteOn` con `velocity == 0`) mediante colas FIFO indexadas por `(trackIndex, channel, pitch)`.
6. Agrupa los eventos por `(trackIndex, channel)` generando una `Part` independiente para cada pista/canal, separando el canal 9 con `isPercussion: true` y `GmPercussionMap`.
7. Cuantiza inicios y duraciones sobre `PPQ = 960` preservando tresillos (`320`, `640`, `160` ticks), divide notas que cruzan barra de compas asignando `tieStart`/`tieStop`, y deletrea alturas melodicas con `Key` y `SpelledPitch` cubriendo el rango MIDI `0..127` (octavas `-1..9`).
8. Retorna `ParsedScoreResult` con `package`, `fullSongScore`, `ppq960Score` y `midiParts`.

### 4.3 Flujos Alternativos y de Error
- **Cabecera corrupta o tamano insuficiente (`< 14` bytes o sin firma `MThd`)**: Lanza `FormatException` explicita.
- **Division PPQ nula (`0`) o codificacion SMPTE**: Adopta PPQ seguro de respaldo (`480`) sin lanzar error por division entre cero.
- **`NoteOff` sin `NoteOn` previo**: Se ignora de forma segura sin producir notas invalidas.
- **`NoteOn` abierto al fin de pista**: Se cierra en el ultimo tick de pista si la duracion es positiva (anadiendo advertencia) o se descarta limpiamente si la duracion es cero.
