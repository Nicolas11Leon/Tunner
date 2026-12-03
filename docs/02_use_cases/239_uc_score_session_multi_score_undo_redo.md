# Caso de Uso 239: ScoreSession Central Multi-Partitura con Undo/Redo Unico

- **ID:** UC-239
- **Titulo:** Gestion centralizada de multiples partituras por `scoreId`, historial unico de Undo/Redo y voces independientes por pentagrama
- **Fase:** Fase 6 (P6 - MCP-Compositor)
- **Historia Asociada:** A2-US-6.3 (#361)

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
graph TD
    Agent["Agente MCP / Cliente Headless"] -->|tunner_score_create / mutaciones| Notation["NotationEditorMcpModule"]
    Agent -->|tunner_project_load / tunner_library_load_song| ProjectLib["ProjectLibraryMcpModule"]
    Agent -->|tunner_import_score / tunner_transcribe_wav| Importers["ImportersOmrMcpModule"]
    Notation -->|setActiveScore / undoScore / redoScore| Facade["TunnerHeadlessFacade"]
    ProjectLib -->|setActiveScore| Facade
    Importers -->|setActiveScore| Facade
    Facade -->|Administra estado multi-partitura| Session["ScoreSession"]
    Session -->|Indexa por scoreId| Registry["Mapa de Partituras (scoreId -> ScoreSessionEntry)"]
    Session -->|Registra snapshots unicos| History["Pila Unica Undo / Redo"]
```

---

## 2. Diagrama de Secuencia / Flujo (Mermaid)

```mermaid
sequenceDiagram
    participant Client as Cliente / Modulo MCP
    participant Facade as TunnerHeadlessFacade
    participant Session as ScoreSession
    participant IPC as TunnerIpcBridge

    Client->>Facade: setActiveScore(scoreA, scoreId: "score_a", composer: "Bach")
    Facade->>Session: setActiveScore(scoreA, scoreId: "score_a", composer: "Bach")
    Session->>Session: Guarda snapshot previo en _undoStack y limpia _redoStack
    Session->>Session: Registra entries["score_a"] y activeScoreId = "score_a"
    Facade->>IPC: emitIpcEvent("ui.score.updated", {scoreId: "score_a", ...})

    Client->>Facade: setActiveScore(scoreB, scoreId: "score_b", composer: "Mozart")
    Facade->>Session: setActiveScore(scoreB, scoreId: "score_b", composer: "Mozart")
    Session->>Session: Guarda snapshot (con score_a preservado) en _undoStack
    Session->>Session: Registra entries["score_b"] y activeScoreId = "score_b"

    Client->>Facade: selectActiveScore("score_a")
    Facade->>Session: selectActiveScore("score_a")
    Session->>Session: Registra transicion en _undoStack, activeScoreId = "score_a"

    Client->>Facade: undoScore()
    Facade->>Session: undo()
    Session->>Session: Empuja snapshot actual a _redoStack y restaura snapshot previo ("score_b")
    Facade->>IPC: emitIpcEvent("ui.score.updated", {scoreId: "score_b", ...})
```

---

## 3. Precondiciones y Postcondiciones

- **Precondiciones:**
  - `TunnerHeadlessFacade` inicializado con su instancia central de `ScoreSession`.
  - Modelos de dominio puros (`HierarchicalScore`, `MeasureEntity`, `HierarchicalNote`, `SongPackage`) disponibles sin dependencias de Flutter UI.
- **Postcondiciones:**
  - Toda mutacion o cambio de partitura activa (`setActiveScore`, `selectActiveScore`, `updateActiveScore`, `tunner_score_*`, `tunner_project_load`, `tunner_library_load_song`, `tunner_song_decompose`, `tunner_import_*`, `tunner_transcribe_*`) queda indexada por `scoreId` en `ScoreSession` y registrada en su pila unica de `undo`/`redo`.
  - Cambiar de `scoreId` preserva intactas las demas partituras registradas en la sesion y mantiene aislado el `composer` y metadatos de cada partitura.
  - `undo()` y `redo()` son deterministas y restauran tanto la partitura activa (`activeScoreId`) como el estado exacto de todas las partituras de la sesion, incluidas las voces numeradas independientemente por pentagrama (`staff`, `voice`).

---

## 4. Flujo Principal

1. El cliente o modulo MCP crea o carga una partitura A (`scoreId: "score_a"`). `TunnerHeadlessFacade` delega en `ScoreSession`, que registra `"score_a"` en el mapa de entradas, actualiza `activeScoreId` a `"score_a"` y apila el snapshot previo en `_undoStack`.
2. Si la partitura posee multiples pentagramas (`staffCount > 1`), la inicializacion crea voces numeradas independientemente por pentagrama (`staff: s, voice: 1`), evitando voces fantasma en pentagramas secundarios.
3. El cliente edita notas o acordes en distintas combinaciones `(staff, voice)` (por ejemplo, `staff: 1, voice: 1`, `staff: 1, voice: 2`, `staff: 2, voice: 1`, `staff: 2, voice: 2`). Cada mutacion registra un snapshot en la pila unica de `ScoreSession`.
4. El cliente crea, importa o activa una partitura B (`scoreId: "score_b"`). `ScoreSession` conserva `"score_a"` en su indice multi-partitura, cambia `activeScoreId` a `"score_b"` con su propio `composer`, y registra la transicion en `_undoStack`.
5. El cliente puede conmutar nuevamente a `"score_a"` mediante `selectActiveScore("score_a")` o `setActiveScore(..., scoreId: "score_a")` sin perder el estado de `"score_b"`.
6. Al invocar `undo()` o `tunner_score_undo`, `ScoreSession` revierte deterministamente la ultima transicion (ya sea una edicion interna o un cambio de `scoreId`), y `redo()` / `tunner_score_redo` la reaplica con exactitud.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Seleccion de `scoreId` inexistente):** `selectActiveScore("inexistente")` retorna `false` (o `null` en `ScoreSession`) sin mutar `_activeScoreId` ni contaminar `_undoStack`.
- **FA-02 (`undo` o `redo` con pila vacia):** Retorna `null` (o `applied: false` en MCP) de manera idempotente sin alterar el estado activo.
- **FA-03 (Limpieza temporal de partitura activa via `setActiveScore(null)`):** Desactiva `activeScoreId` (`null`) conservando las partituras indexadas y registrando la transicion en `_undoStack` para permitir su restauracion con `undo()`.
- **FA-04 (Mutacion sobre `(staff, voice)` aislado):** Cualquier insercion, modificacion o eliminacion en `(staff: 2, voice: 1)` preserva intactas todas las notas de `(staff: 1, voice: 1)`, `(staff: 1, voice: 2)` y `(staff: 2, voice: 2)`.
