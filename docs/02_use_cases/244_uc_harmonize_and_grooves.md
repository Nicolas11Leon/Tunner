# Caso de Uso 244: Armonización Algorítmica, Generación de Grooves y Fusión de Stems

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-244-HARMONIZE-AND-GROOVES`
- **Nombre Canónico:** `Armonizar melodías con conducción de voces, generar grooves con batería en canal 10 y fusionar stems en ScoreSession`
- **Fase Asociada:** `Fase 4`
- **Actor Principal:** `Agente de Composición / Músico vía MCP`
- **Actores Secundarios:** `ScoreSession`, `HarmonizationEngine`, `GrooveGeneratorEngine`, `SongDecomposerService`, `CanonicalMidiExporter`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Permite a un agente o usuario crear una melodía o descomponer una canción y enriquecerla instantáneamente con armonización polifónica real (SATB, block, alberti, waltz, arpeggio, bass), acompañamientos de bajo y batería General MIDI (canal 10), y stems fusionados como partes reales exportables en MusicXML, MIDI SMF Format 1, ABC y PDF.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Agente MCP / Músico))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC1(["UC-244a: Armonizar Melodía (tunner_harmonize)"])
        UC2(["UC-244b: Generar Groove (tunner_groove_generate)"])
        UC3(["UC-244c: Descomponer y Fusionar Stems (tunner_song_decompose)"])
        Export(["Exportar MIDI Format 1 / MusicXML / PDF"])
    end
    Actor --> UC1
    Actor --> UC2
    Actor --> UC3
    UC1 --> Export
    UC2 --> Export
    UC3 --> Export
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El servidor MCP de Tunner está inicializado (`all` o `--toolset=composition`).
2. Para armonizar o generar grooves sobre una partitura existente, `ScoreSession` contiene una partitura activa (o se proveen parámetros explícitos como `chords` / `measureCount`).

### 3.2 Postcondiciones
1. `ScoreSession` contiene las nuevas partes/pentagramas reales con notas válidas en sus respectivos rangos.
2. Las pistas de batería quedan marcadas para el canal MIDI 10 (índice `9`) y se exportan en dicho canal en SMF Format 1.
3. Los stems de `tunner_song_decompose` quedan fusionados como partes exportables en `ScoreSession`.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Agente MCP
    participant MCP as NotationEditorMcpModule
    participant Harm as HarmonizationEngine / GrooveGeneratorEngine
    participant Sess as ScoreSession
    participant Midi as CanonicalMidiExporter

    U->>MCP: tools/call tunner_harmonize (style="chorale")
    MCP->>Sess: Lee partitura activa y melodía
    MCP->>Harm: Calcula voces SATB sin 5as/8as paralelas
    Harm-->>MCP: Voces + métricas de conducción
    MCP->>Sess: updateActiveScore (multi-pentagrama + tracks)
    MCP-->>U: JSON con partes y métricas
    U->>MCP: tools/call tunner_groove_generate (style="rock_8")
    MCP->>Harm: Genera bajo + batería GM
    MCP->>Sess: Añade partes bass + drums (canal 10)
    U->>MCP: tools/call tunner_export_midi (format=1)
    MCP->>Midi: exportScore(..., percussionStaves={drumsStaff})
    Midi-->>U: SMF Format 1 con batería en canal 10 (0x99)
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. **Paso 1:** El actor crea una partitura y escribe una melodía (o invoca `tunner_song_decompose`).
2. **Paso 2:** El actor invoca `tunner_harmonize` especificando el estilo (`chorale`, `block`, `alberti`, `waltz`, `arpeggio`, `bass`).
3. **Paso 3:** `HarmonizationEngine` infiere o usa los acordes provistos, resuelve la conducción de voces evitando quintas/octavas paralelas y respetando rangos, y actualiza `ScoreSession`.
4. **Paso 4:** El actor invoca `tunner_groove_generate` con el estilo deseado (`root_fifth`, `walking`, `rock_8`, `bossa`, `waltz`).
5. **Paso 5:** `GrooveGeneratorEngine` genera las líneas de bajo y batería GM y las añade a `ScoreSession`.
6. **Paso 6:** El actor exporta con `tunner_export_midi` o `tunner_export_musicxml`, obteniendo todas las partes reales y la batería en el canal MIDI 10.

---

## 6. Flujos Alternativos y Excepciones

### Flujo Alternativo A1: Descomposición con fusión automática
- Al invocar `tunner_song_decompose`, `SongDecomposerService.mergeStemsIntoScore` fusiona los stems generados en `ScoreSession` de manera automática (`mergeStems: true` por defecto).

### Flujo de Excepción E1: Parámetros inválidos o ausencia de partitura
- Si `style` es desconocido o no hay partitura activa sin `chords`/`measureCount`, el servidor responde con `McpToolResult.error` descriptivo sin modificar `ScoreSession`.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Offline-First:** Procesamiento 100% local en Dart puro sin red ni microservicios.
- **Conducción de Voces:** Cero quintas/octavas paralelas obvias y cero violaciones de rango en `chorale`.
- **Estándar MIDI:** Batería estrictamente en canal 10 (0-based `9`).
