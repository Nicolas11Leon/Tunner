# ADR 0254: ScoreSession Central Multi-Partitura con Historial Unico Undo/Redo

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Fase:** Fase 6 (P6 - MCP-Compositor)
- **Historia:** A2-US-6.3 (#361)

---

## Contexto

La auditoria forense v2 (hallazgos **MCP-12** y **MCP-25**) identifico dos defectos estructurales en la gestion de sesiones de partitura del servidor MCP:
1. El estado de la partitura activa estaba fragmentado: `TunnerHeadlessFacade` solo almacenaba un unico `HierarchicalScore? _activeScore`, mientras `NotationEditorMcpModule` mantenia de forma privada `_activeScoreId`, `_activeComposer` y un `ScoreUndoRedoHistory` local que se limpiaba al crear una partitura nueva y quedaba desincronizado cuando `ProjectLibraryMcpModule` o `ImportersOmrMcpModule` invocaban `facade.setActiveScore(...)`.
2. La creacion de partituras multi-pentagrama asignaba `voice: s` para el pentagrama `s`, generando voces fantasma cuando se editaba la voz `1` de pentagramas secundarios (`staff >= 2`).

## Decisión

Se decide:
1. Introducir **`ScoreSession`** como entidad de dominio puro en `lib/features/sheet_music/domain/score_session.dart` (y re-exportada en `lib/mcp/facade/score_session.dart`), integrada directamente en `TunnerHeadlessFacade`.
2. Modelar el historial de la sesion mediante una **pila unica Memento** (`_undoStack` / `_redoStack` de `ScoreSessionSnapshot`) que captura conjuntamente el `activeScoreId` y el mapa `scoreId -> ScoreSessionEntry`. De este modo, tanto las mutaciones de notas/compases como los cambios de partitura (`setActiveScore`, `selectActiveScore`, cargas de proyecto o importaciones) son reversibles y reaplicables de forma determinista sin perder ninguna partitura registrada.
3. Unificar a todos los modulos MCP (`NotationEditorMcpModule`, `ProjectLibraryMcpModule`, `ImportersOmrMcpModule`, `EarTrainingMcpModule`, `AutotuneMetronomeMcpModule`) sobre `facade.scoreSession` eliminando silos privados de historial, identificador o compositor.
4. Estandarizar la numeracion independiente de voces por pentagrama, inicializando `voice: 1` por cada `staff` (`1..staffCount`) en creacion y adicion de compases y preservando todas las tuplas `(staff, voice)` en edicion e historial.

## Consecuencias

- **Positivas:**
  - Cero perdida de estado al alternar entre multiples partituras por `scoreId`.
  - `undo()` y `redo()` coherentes entre creacion, edicion, importacion, transcripcion y carga de biblioteca/proyectos.
  - Aislamiento limpio de compositor y metadatos por `scoreId` (resuelve MCP-12) y eliminacion de voces fantasma en multi-pentagrama (resuelve MCP-25).
  - Reutilizable tanto en el servidor MCP headless como en futuras integraciones con la GUI (P6.5).
- **Negativas / Trade-offs:**
  - La pila unica de sesion vincula el undo/redo de cambios de partitura y ediciones en un mismo orden cronologico global; para evitar crecimiento excesivo de memoria, se acota con `maxHistoryLength = 100` y se comparten instancias inmutables de `HierarchicalScore`.
