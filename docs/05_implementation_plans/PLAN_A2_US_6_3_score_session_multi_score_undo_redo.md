# Plan de Implementacion: A2-US-6.3 ScoreSession Central Multi-Partitura con Undo/Redo Unico

## Metadatos del Plan

- **ID del Plan:** `PLAN-FASE6-SCORE-SESSION-2026-01`
- **Titulo de la Implementacion:** ScoreSession Central Multi-Partitura con Undo/Redo Unico y Voces Numeradas por Pentagrama
- **Fase del Proyecto:** `Fase 6`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [0254_central_score_session_multi_score_undo_redo.md](../04_adrs/0254_central_score_session_multi_score_undo_redo.md)
- **Documento Funcional Base:** [DOC_A2_US_6_3_score_session_multi_score_undo_redo.md](../03_technical_specifications/DOC_A2_US_6_3_score_session_multi_score_undo_redo.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar una sesion central multi-partitura (`ScoreSession`) en `TunnerHeadlessFacade` que administre multiples partituras indexadas por `scoreId`, mantenga un `activeScoreId` y una pila unica determinista de `undo`/`redo` para toda transicion `setActiveScore` y mutacion de partitura, preservando voces numeradas independientemente por pentagrama `(staff, voice)` y manteniendo el 100% de compatibilidad con las pruebas existentes en `test/mcp/`.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Creacion de `lib/features/sheet_music/domain/score_session.dart` y re-export en `lib/mcp/facade/score_session.dart`.
  - Integracion de `ScoreSession` en `lib/mcp/facade/tunner_headless_facade.dart`.
  - Refactorizacion de `lib/mcp/modules/notation_editor_mcp_module.dart` para delegar estado, historial y `scoreId`/`composer` en `facade.scoreSession` y corregir la inicializacion de voces por pentagrama (`voice: 1` por cada `staff`).
  - Actualizacion de `ProjectLibraryMcpModule`, `ImportersOmrMcpModule`, `EarTrainingMcpModule`, `AutotuneMetronomeMcpModule` y `ScoreEditorOperations.addMeasure` para respetar `scoreId`, `composer` y voces por pentagrama.
  - Documentacion canonica (UC-239, DOC, ADR 0254, PLAN) y suite de pruebas `test/mcp/a2_us_6_3_score_session_undo_redo_test.dart`.
- **Excluido (Out-of-Scope):**
  - Nuevo toolset de composicion P6.3 (`--toolset=composition`, historia A2-US-6.5 / #363).
  - Alteracion de conteos de tools/resources/prompts MCP que romperian contratos existentes de E2E/modulos.
  - Sincronizacion bidireccional con widgets de Flutter GUI (P6.5 / #366).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5` (Pure Dart en dominio y capa MCP).
  - Flutter SDK: Canal `stable` (ejecucion de pruebas y analizador).
  - Cero nuevas dependencias externas ni FFI.
- **Riesgo Tecnologico:**
  - Bajo. Es indispensable preservar los contratos actuales de `TunnerHeadlessFacade`, `NotationEditorMcpModule` y los conteos exactos de primitivos MCP verificados en `test/mcp/e2e/tunner_mcp_server_e2e_test.dart` y `test/mcp/modules/`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Canonica Previa
- [x] Redactar UC-239, DOC `DOC_A2_US_6_3`, ADR `0254` y este Plan de Implementacion siguiendo las plantillas en `docs/templates/`.

### Paso 2: Capa de Dominio (`ScoreSession` y Voces por Pentagrama)
- [ ] Crear `lib/features/sheet_music/domain/score_session.dart` (`ScoreSessionEntry`, `ScoreSessionSnapshot`, `ScoreSession`).
- [ ] Actualizar `ScoreEditorOperations.addMeasure` en `lib/features/score_editor/domain/score_editor_domain.dart` para inicializar silencios `voice: 1` en cada pentagrama `1..staffCount`.

### Paso 3: Integracion en `TunnerHeadlessFacade` y Modulos MCP
- [ ] Crear `lib/mcp/facade/score_session.dart` re-exportando el modelo de dominio.
- [ ] Integrar `ScoreSession` en `lib/mcp/facade/tunner_headless_facade.dart` (`setActiveScore`, `selectActiveScore`, `undoScore`, `redoScore`, snapshots e IPC).
- [ ] Conectar `NotationEditorMcpModule`, `ProjectLibraryMcpModule`, `ImportersOmrMcpModule`, `EarTrainingMcpModule` y `AutotuneMetronomeMcpModule` con `facade.scoreSession` y corregir `voice: 1` por pentagrama en `NotationEditorMcpModule`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Escribir `test/mcp/a2_us_6_3_score_session_undo_redo_test.dart`.
- [ ] Ejecutar `dart format`, `flutter analyze --no-pub` y `flutter test --no-pub` sobre los nuevos tests y `test/mcp/`.
- [ ] Realizar `git add` y `git commit` unicamente dentro de `/tmp/tunner-wt-6-3`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `e15a459` en la rama `audit2/p6/us-6-3-scoresession-central-multi-partitura-con`.
- **Mitigacion Inmediata:** Reversion atomica mediante `git revert` o `git reset --hard e15a459` en el worktree aislado si alguna prueba de regresion fallara.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a [AGENTS.md](../../AGENTS.md) y cero emojis.
- [ ] `ScoreSession` administra multiples partituras por `scoreId` con `activeScoreId` y pila unica de `undo`/`redo`.
- [ ] Toda transicion `setActiveScore` y mutacion sobre partitura activa se registra en la historia unica con `undo()`/`redo()` deterministas.
- [ ] Voces numeradas independientemente por pentagrama (`staff` + `voice`) soportadas y preservadas.
- [ ] `dart format`, `flutter analyze --no-pub` y `flutter test --no-pub` en verde al 100%.
