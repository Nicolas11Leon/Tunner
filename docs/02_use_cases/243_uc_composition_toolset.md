# Caso de Uso 243: Toolset de Composición Musical Ergonómico vía MCP (`A2-US-6.5`)

- **ID:** `UC-243`
- **Historia Asociada:** `A2-US-6.5 (#363)` (`MCP-16`, `MCP-17`)
- **Actor Principal:** Agente de IA / Cliente MCP (ej. IDE, CLI o asistente de composición)
- **Estado:** `Approved`
- **Fecha:** `2026-12-03`

---

## 1. Descripción General

Permitir que un agente MCP inicie el servidor en el perfil enfocado `--toolset=composition` (reduciendo drásticamente el catálogo `tools/list` frente a las 162+ herramientas totales) y componga una obra musical completa multi-parte (proyecto, partes instrumentales, melodía/acompañamiento con figuras rítmicas, puntillos, tuplas, dinámicas, articulaciones, letra y cifrado armónico) mediante herramientas ergonómicas sin cálculo manual de ticks, manteniendo validación estricta sin fallbacks silenciosos (`A2-US-6.4`) y soporte completo de `ScoreSession` undo/redo y exportación.

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart LR
    Agent(["Agente MCP"])
    Server["Tunner MCP Server (--toolset=composition)"]

    subgraph UC_Composition["Composición Musical MCP (A2-US-6.5)"]
        UC1["UC-243.1: Descubrir catálogo reducido (tools/list)"]
        UC2["UC-243.2: Crear proyecto musical (tunner_project_new)"]
        UC3["UC-243.3: Agregar partes instrumentales (tunner_part_add)"]
        UC4["UC-243.4: Escribir notas con figuras, dinámica, articulación y letra (tunner_notes_write)"]
        UC5["UC-243.5: Escribir cifrado armónico (tunner_chords_write)"]
        UC6["UC-243.6: Validar, deshacer/rehacer y exportar (MusicXML/MIDI/ABC/PDF)"]
    end

    Agent --> Server
    Server --> UC1
    Agent --> UC2
    Agent --> UC3
    Agent --> UC4
    Agent --> UC5
    Agent --> UC6
```

---

## 3. Diagrama de Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    participant A as Agente MCP
    participant S as Tunner MCP Server (--toolset=composition)
    participant N as NotationEditorMcpModule
    participant Sess as ScoreSession

    A->>S: initialize + tools/list
    S-->>A: Catálogo reducido (~16 tools, parámetros camelCase con description)

    A->>N: tunner_project_new(title, composer, bpm=120, timeSignature="4/4", measureCount=4)
    N->>Sess: setActiveScore(HierarchicalScore v2 PPQ=960)
    N-->>A: {scoreId, title, bpm, timeSignature, ticksPerQuarter: 960}

    A->>N: tunner_part_add(partId="melody", name="Flute", instrument="flute", clef="treble")
    N->>Sess: updateActiveScore(staffCount++, AudioTrack)
    N-->>A: {partId, staff, staffCount}

    A->>N: tunner_notes_write(measureIndex=0, partId="melody", notes=[{pitch:"C5", duration:"quarter", dynamic:"mf", articulation:"legato", lyric:"Sol"}, ...])
    N->>N: Validación estricta (pitch, duration, dots, tuplet, dynamic, articulation, bounds)
    N->>Sess: updateActiveScore(updatedMeasures)
    N-->>A: {measureIndex: 0, writtenCount, occupiedTicks, isValidMeasure: true}

    A->>N: tunner_chords_write(chords=[{measureIndex: 0, symbol:"Cmaj7"}, {measureIndex: 1, symbol:"G7"}])
    N->>N: ChordSymbol.parse() estricto
    N->>Sess: updateActiveScore(chordTrack)
    N-->>A: {writtenCount: 2, chords: [...]}

    A->>N: tunner_score_validate / tunner_export_musicxml
    N-->>A: Score válido y MusicXML exportado
```

---

## 4. Precondiciones y Postcondiciones

### Precondiciones
1. El servidor MCP de Tunner se inicia con `--toolset=composition` (o `TunnerMcpBootstrap.createRegistry(..., toolset: 'composition')`).
2. El workspace configurado existe y es accesible por `WorkspacePathGuard`.

### Postcondiciones
1. `ScoreSession` contiene el proyecto activo en resolución canónica `PPQ = 960` (`schemaVersion = 2`) con todas sus partes, notas expresivas (figuras, puntillos, tuplas, dinámicas, articulaciones, letra) y cifrado armónico (`ChordTrack`).
2. Toda mutación queda registrada en el historial Memento unificado (`undo`/`redo`).
3. La partitura pasa `tunner_score_validate` y es exportable a MusicXML, MIDI, ABC y PDF.

---

## 5. Flujo Principal (Composición de Canción Completa)

1. El agente solicita `tools/list` y recibe únicamente el subconjunto enfocado de composición (~16 herramientas en lugar de 162+).
2. El agente invoca `tunner_project_new` con título, compositor, tempo (`bpm`), métrica (`timeSignature`), armadura (`keySignatureFifths`) y cantidad de compases (`measureCount`).
3. El agente agrega partes instrumentales (ej. melodía vocal/flauta y acompañamiento de piano) con `tunner_part_add`.
4. El agente escribe compás por compás mediante `tunner_notes_write` especificando figuras rítmicas (`whole`, `half`, `quarter`, `eighth`, `16th`, `32nd`, `64th`), `dots`, `tuplet`, `dynamic`, `articulation` y `lyric` sin calcular ticks manualmente.
5. El agente escribe la progresión armónica con `tunner_chords_write` (ej. `Cmaj7`, `Am7`, `Dm7`, `G7`).
6. El agente valida el proyecto con `tunner_score_validate` y opcionalmente exporta con `tunner_export_musicxml`, `tunner_export_midi`, `tunner_export_abc` o guarda con `tunner_project_save`.

---

## 6. Flujos Alternativos y de Error (Validación Estricta A2-US-6.4)

- **E1 (Toolset inválido):** Si se pasa `--toolset=unknown` por CLI o `createRegistry(..., toolset: 'unknown')`, el servidor rechaza el arranque de forma explícita (`McpException` / `ArgumentError`) sin fallback silencioso.
- **E2 (Sin proyecto activo):** Invocar `tunner_part_add`, `tunner_notes_write` o `tunner_chords_write` sin haber creado o cargado un proyecto retorna error explícito `McpToolResult.error(...)`.
- **E3 (Desbordamiento de compás):** Si la suma de duraciones en `tunner_notes_write` excede `expectedTotalTicks` del compás, la operación falla explícitamente sin truncar notas.
- **E4 (Pitch, figura, dinámica, articulación o acorde inválido):** Valores como `"XYZ"`, `"C9"`, `"triplet_magic"`, `"fff+"`, `"staccatissimo_x"` o `"H#99"` son rechazados con mensaje descriptivo sin fallback a `C4` ni valores por defecto.
- **E5 (Parte inexistente):** Si `partId` no existe en el proyecto activo, `tunner_notes_write` rechaza la llamada sin redirigir silenciosamente al pentagrama 1.
