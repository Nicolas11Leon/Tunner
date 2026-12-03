# Especificacion Tecnica: A2-US-6.3 ScoreSession Central Multi-Partitura con Undo/Redo Unico

## Metadatos del Documento

- **ID del Documento:** `DOC-FASE6-SCORE-SESSION-2026-01`
- **Titulo Oficial:** Especificacion de ScoreSession Central Multi-Partitura, Historial Unico Undo/Redo y Voces Numeradas por Pentagrama
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-03`
- **Ultima Modificacion:** `2026-12-03`
- **Fase Asociada:** `Fase 6`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Este documento especifica el diseno e implementacion de `ScoreSession`, la sesion central multi-partitura integrada en `TunnerHeadlessFacade`, destinada a resolver los hallazgos de auditoria **MCP-12** y **MCP-25** (Historia **A2-US-6.3 / #361**). `ScoreSession` unifica el registro de multiples partituras indexadas por `scoreId`, mantiene el puntero `activeScoreId` y provee una pila unica determinista de transacciones Memento (`undo`/`redo`) compartida por todos los modulos MCP (`NotationEditorMcpModule`, `ProjectLibraryMcpModule`, `ImportersOmrMcpModule`, `EarTrainingMcpModule`, `AutotuneMetronomeMcpModule`). Adicionalmente, normaliza la numeracion de voces de forma independiente por pentagrama `(staff, voice)`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
En la arquitectura previa:
1. `NotationEditorMcpModule` mantenia estado privado aislado (`_activeScoreId`, `_activeComposer`, `_history = ScoreUndoRedoHistory()`), desconectado de `TunnerHeadlessFacade`.
2. Cuando otro modulo (`ProjectLibraryMcpModule` o `ImportersOmrMcpModule`) invocaba `facade.setActiveScore(...)`, el historial `_history` de `NotationEditorMcpModule` quedaba desincronizado y arrastraba `_activeScoreId` y `_activeComposer` de la partitura previa (MCP-12).
3. Llamar `tunner_score_create` ejecutaba `_history.clear()`, destruyendo la partitura anterior y su historial sin posibilidad de conmutar entre partituras o deshacer la transicion.
4. En compases multi-pentagrama (`staffCount > 1`), `tunner_score_create` inicializaba el pentagrama `s` con `voice: s` (por ejemplo `staff: 2, voice: 2`), dejando un silencio huerfano en voz 2 cuando el usuario o agente editaba `staff: 2, voice: 1` (MCP-25).

### 2.2 Fundamento Musical y Estructural
En notacion musical estandar (MusicXML 3.1/4.0, MIDI SMF Format 1 y SMuFL), cada pentagrama (`staff >= 1`) contiene sus propias capas polifonicas numeradas a partir de la voz principal (`voice = 1, 2, ...`). La tupla `(staff, voice)` identifica univocamente un flujo ritmico independiente dentro de cada compas (`MeasureEntity`). Las operaciones de edicion y el historial de sesion deben preservar integramente estas tuplas sin colapsar ni contaminar pentagramas o voces adyacentes.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Registro Multi-Partitura por `scoreId`):** `ScoreSession` almacena un mapa ordenado de `ScoreSessionEntry` indexado por `scoreId`, donde cada entrada conserva `scoreId`, `score` (`HierarchicalScore`), `composer` y `songPackage` opcional.
- **REQ-02 (Partitura Activa `activeScoreId`):** `ScoreSession` expone `activeScoreId`, `activeScore`, `activeComposer`, `activeEntry` y metodos de consulta (`scoreIds`, `scores`, `getScore(scoreId)`, `containsScore(scoreId)`).
- **REQ-03 (Pila Unica Memento de `undo`/`redo`):** Toda transicion de estado (`setActiveScore`, `selectActiveScore`, `updateActiveScore`) registra un `ScoreSessionSnapshot` inmutable en `_undoStack` y limpia `_redoStack`, permitiendo `undo()` y `redo()` deterministas incluso a traves de cambios de `scoreId` y cargas desde otros modulos MCP.
- **REQ-04 (Integracion Total en `TunnerHeadlessFacade` y Modulos MCP):** `TunnerHeadlessFacade` delega `activeScore`, `activeScoreId`, `activeComposer`, `setActiveScore`, `selectActiveScore`, `undoScore` y `redoScore` en `scoreSession`. `NotationEditorMcpModule`, `ProjectLibraryMcpModule`, `ImportersOmrMcpModule`, `EarTrainingMcpModule` y `AutotuneMetronomeMcpModule` operan sobre esta sesion central sin silos locales.
- **REQ-05 (Voces Numeradas Independientemente por Pentagrama):** La creacion de partituras y adicion de compases multi-pentagrama inicializan cada pentagrama `s` (`1..staffCount`) con `voice: 1` por defecto; las mutaciones y el historial preservan cualquier combinacion `(staff, voice)` sin interferencias entre pentagramas.
- **REQ-06 (Compatibilidad Retroactiva):** Los conteos de recursos, herramientas y prompts MCP existentes, asi como todas las firmas publicas previas de `TunnerHeadlessFacade` y `NotationEditorMcpModule`, permanecen 100% compatibles con las suites en `test/mcp/`.

### 3.2 Casos de Borde y Condiciones de Error
- **Cambio de `scoreId` inexistente:** `selectActiveScore(scoreId)` retorna `false` sin modificar el estado ni el historial.
- **Desactivacion explicita (`setActiveScore(null)`):** Deja `activeScoreId` en `null` y registra la transicion en `_undoStack` conservando las entradas del mapa para recuperacion mediante `undo()`.
- **Operaciones sin cambios reales (No-Op):** Asignar exactamente la misma entrada activa no duplica snapshots en `_undoStack`.
- **Limite de profundidad de historial:** Acotado por `maxHistoryLength` (default `100`) con politica FIFO para evitar crecimiento ilimitado de memoria.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `lib/features/sheet_music/domain/score_session.dart` (Pure Dart, cero dependencias Flutter):
  - `ScoreSessionEntry`: Entidad inmutable con `scoreId`, `score`, `composer`, `songPackage?`, `toSongPackage()`.
  - `ScoreSessionSnapshot`: Memento inmutable con `activeScoreId`, copia inmutable del mapa `entries` y `transitionLabel`.
  - `ScoreSession`: Gestor central con `_entries`, `_activeScoreId`, `_undoStack`, `_redoStack`, `allocateScoreId()`, `setActiveScore()`, `selectActiveScore()`, `updateActiveScore()`, `undo()`, `redo()`, `clear()`.
- `lib/features/score_editor/domain/score_editor_domain.dart`:
  - `addMeasure` inicializa silencios con `voice: 1` para cada pentagrama `1..staffCount`.

### 4.2 Capa MCP / Fachada Headless
- `lib/mcp/facade/score_session.dart`: Re-exporta `ScoreSession`, `ScoreSessionEntry` y `ScoreSessionSnapshot` desde dominio puro.
- `lib/mcp/facade/tunner_headless_facade.dart`: Instancia `final ScoreSession scoreSession`, delega `activeScore`, `activeScoreId`, `activeComposer`, `setActiveScore(...)`, `selectActiveScore(...)`, `undoScore()`, `redoScore()`, y enriquece `getServerStatusSnapshot()` y eventos IPC `ui.score.updated` con `scoreId`.
- `lib/mcp/modules/notation_editor_mcp_module.dart`: Consume `facade.scoreSession` como unica fuente de verdad para `activeScoreId`, `activeComposer`, edicion, `tunner_score_undo`, `tunner_score_redo`, `tunner://score/active` y `tunner://score/history/status`; inicializa cada pentagrama con `voice: 1`.
- `lib/mcp/modules/project_library_mcp_module.dart`, `importers_omr_mcp_module.dart`, `ear_training_mcp_module.dart`, `autotune_metronome_mcp_module.dart`: Propaga `scoreId`, `composer` y `songPackage` al invocar `facade.setActiveScore(...)`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad de Snapshot / Conmutacion:** $O(K)$ donde $K$ es el numero de partituras en sesion (tipicamente $K \le 20$), compartiendo instancias inmutables de `HierarchicalScore` sin clonacion profunda de arrays de notas.
- **Consumo de Memoria:** Acotado por `maxHistoryLength = 100` y referencias compartidas a entidades inmutables (`HierarchicalScore`, `MeasureEntity`, `HierarchicalNote`).
- **Determinismo:** Cero temporizadores, hilos ni espera activa en `ScoreSession`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Suite especifica `test/mcp/a2_us_6_3_score_session_undo_redo_test.dart` cubriendo multi-partitura por `scoreId`, registro de `setActiveScore` en undo/redo unico, integracion entre `NotationEditorMcpModule` / `ProjectLibraryMcpModule` / `ImportersOmrMcpModule`, y voces numeradas por pentagrama.
- [x] Suite de regresion completa `test/mcp/modules/`, `test/mcp/e2e/`, `test/mcp/protocol/` y `test/features/score_editor/`.
- [x] `dart format` y `flutter analyze --no-pub` sin errores ni advertencias nuevas.

---

## 7. Referencias Técnicas y Bibliografía

1. *Auditoria Forense Integral v2 - Hallazgos MCP-12 y MCP-25* (`docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md`).
2. *Plan Maestro Auditoria v2 - Fase P6.2* (`docs/05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md`).
3. *W3C MusicXML 4.0 Specification - Multi-staff `<staff>` and `<voice>` streams*.
