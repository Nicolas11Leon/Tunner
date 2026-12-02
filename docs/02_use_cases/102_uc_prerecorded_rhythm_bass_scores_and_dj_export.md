# Caso de Uso 102: Partituras Pregrabadas de Beats de Bajo por Ritmo y Carga en Consola DJ

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-102-PRERECORDED-RHYTHM-BASS-SCORES`
- **Nombre Canónico:** `Consultar partituras pregrabadas de beats de bajo por genero ritmico y cargarlas en la Consola DJ`
- **Fase Asociada:** `Fase 8`
- **Actor Principal:** `Bajista / Productor / DJ`
- **Actores Secundarios:** `SongDecomposerService, SongDecomposerModal, DjTrackLoaderModal, DjConsoleViewModel`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Provee una biblioteca precomputada (zero lazy computation) denominada **Partituras Pregrabadas**, compuesta por patrones reales de bajo y acompañamiento ritmico en Clave de Fa y Gran Pentagrama para distintos generos (Rock/Pop, Tumbao Salsa, Bossa Nova, Dembow/Reggaeton, Walking Bass Jazz, Funk Slap y Vals 3/4), permitiendo estudiarlos en el pentagrama o enviarlos directamente a Deck A / Deck B de la Consola DJ.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    User(["Musico / DJ"])
    subgraph TunnerSystem ["Tunner Prerecorded Rhythm & DJ Bridge"]
        UC1["Explorar seccion Partituras Pregrabadas"]
        UC2["Cargar patron de bajo en Clave de Fa al Estudio"]
        UC3["Exportar beat de bajo o ritmo completo a Deck A/B"]
    end
    User --> UC1
    UC1 --> UC2
    UC1 --> UC3
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
- Catalogo eager `SongDecomposerService.getPrerecordedRhythmBassLibrary()` inicializado en memoria.

### 3.2 Postcondiciones
- Cada ritmo cumple estrictamente `score.isValidScore == true` y posee particella de bajo en Clave de Fa (`InstrumentClef.bass`) compensada a tono de concierto al cargarse en la Consola DJ.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario
    participant SM as SongDecomposerModal
    participant S as SongDecomposerService
    participant DJ as DjTrackLoaderModal
    participant DJVM as DjConsoleViewModel

    U->>SM: Abre seccion Partituras Pregrabadas y elige ritmo (ej. Tumbao Salsa)
    SM->>S: getPrerecordedRhythmBassLibrary()
    S-->>SM: Lista eager de SongPackage con bajo en Clave de Fa
    U->>DJ: Selecciona mismo ritmo en Repertorio DJ
    DJ->>DJVM: loadSongPartToDeck(deckId, package, part)
    DJVM-->>U: Deck listo con groove de bajo, BPM y Camelot Key
```

---

## 5. Flujo Principal de Eventos (Happy Path)
1. El usuario abre `SongDecomposerModal` y accede a la seccion **Partituras Pregrabadas**.
2. Elige un genero ritmico (ej. *Walking Bass Jazz* o *Tumbao Salsa*) para visualizar su linea de bajo en Clave de Fa.
3. En `DjTrackLoaderModal`, selecciona el mismo ritmo o su particella de bajo para cargarlo en Deck A o Deck B.

---

## 6. Flujos Alternativos y Excepciones
- Si el instrumento de bajo tiene transposicion escrita (ej. Contrabajo `-12` semitonos), `DjAudioProcessor` compensa a tono de concierto al sintetizar para el Deck.

---

## 7. Criterios de Calidad y No Negociables Asociados
- Cero lazy computation, 100% offline-first y cero emojis en codigo/docs.
