# Caso de Uso 101: Exportar Partituras y Particellas Instrumentales a la Consola de Beats

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-101-BEATS-CONSOLE-EXPORT`
- **Nombre Canónico:** `Seleccionar instrumentos por familia para partituras y exportar particellas transpuestas a la Consola de Beats`
- **Fase Asociada:** `Fase 8`
- **Actor Principal:** `Musico / Productor / DJ`
- **Actores Secundarios:** `SongDecomposerModal, DjAudioProcessor, DjConsoleViewModel, DjTrackLoaderModal`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Permite al usuario filtrar y seleccionar cualquiera de los 42 instrumentos del catalogo oficial por familia acustica (`Maderas`, `Metales`, `Cuerdas`, `Voz`, `Percusion / Teclados`) al descomponer una partitura, y exportar tanto la obra completa como cualquier particella individual (`InstrumentPartEntity`) directamente a Deck A o Deck B de la Consola de Beats compensando automaticamente su transposicion escrita a tono de concierto.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    User(["Musico / Productor"])
    subgraph TunnerSystem ["Tunner Score & Beats Bridge"]
        UC1["Filtrar catalogo de 42 instrumentos por familia"]
        UC2["Generar particellas en SongDecomposerModal"]
        UC3["Sintetizar particella en tono de concierto (DjAudioProcessor)"]
        UC4["Cargar particella en Deck A o Deck B (Consola de Beats)"]
    end
    User --> UC1
    UC1 --> UC2
    UC2 --> UC3
    UC3 --> UC4
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
- Catalogo `InstrumentProfileEntity.standardInstruments` y biblioteca precomputada `SongDecomposerService.getCuratedLibrary()` disponibles offline.

### 3.2 Postcondiciones
- El Deck destino (`A` o `B`) queda cargado con la forma de onda PCM sintetizada en tono de concierto (`concertMidi = writtenMidi + transpositionSemitones`), BPM estimado y clave Camelot detectada.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario
    participant M as DjTrackLoaderModal
    participant VM as DjConsoleViewModel
    participant P as DjAudioProcessor

    U->>M: Selecciona particella (ej. Clarinete Sib o Violonchelo)
    M->>VM: loadSongPartToDeck(deckId, package, part)
    VM->>P: synthesizeInstrumentPartTrack(package, part, deckId)
    P-->>VM: Float32List PCM compensado a tono de concierto
    VM-->>U: Actualiza Deck con BPM, clave Camelot y waveform
```

---

## 5. Flujo Principal de Eventos (Happy Path)
1. El usuario filtra instrumentos por familia en `SongDecomposerModal` o abre la pestaña Repertorio en `DjTrackLoaderModal`.
2. Selecciona una particella instrumental especifica o la obra completa.
3. `DjAudioProcessor` sintetiza la particella compensando la transposicion y aplicando perfil timbrico por rol armonico.
4. `DjConsoleViewModel` carga el buffer resultante en Deck A o Deck B listo para mezcla y beats.

---

## 6. Flujos Alternativos y Excepciones
- Si la particella seleccionada carece de notas sonoras, se sintetiza un bucle rítmico base al tempo de la obra sin division por cero ni clipping.

---

## 7. Criterios de Calidad y No Negociables Asociados
- Cero dependencias externas, 100% offline-first y cero emojis en codigo/docs.
