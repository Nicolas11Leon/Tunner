# Plan de Implementación: Toolset de Composición Musical (`A2-US-6.5`)

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-P6-MCP-2026-65`
- **Título de la Implementación:** `Toolset de composición (--toolset=composition) y herramientas ergonómicas sobre ScoreSession`
- **Fase del Proyecto:** `Global (Audit 2 - Phase 6)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0258](../04_adrs/0258_composition_toolset_and_ergonomic_tools.md)
- **Documento Funcional Base:** [DOC_A2_US_6_5_composition_toolset.md](../03_technical_specifications/DOC_A2_US_6_5_composition_toolset.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Implementar el perfil `--toolset=composition` en el servidor MCP de Tunner junto con cuatro herramientas ergonómicas de composición (`tunner_project_new`, `tunner_part_add`, `tunner_notes_write`, `tunner_chords_write`) con descripciones completas en `inputSchema`, nomenclatura `camelCase`, resolución `PPQ = 960` y validación estricta `A2-US-6.4`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/sheet_music/domain/score_tree.dart`: soporte opcional de `articulation`, `lyric` en `HierarchicalNote` y `chordTrack` en `HierarchicalScore`.
  - `lib/mcp/modules/notation_editor_mcp_module.dart`: nuevas herramientas ergonómicas y `registerCompositionToolset`.
  - `lib/mcp/modules/project_library_mcp_module.dart`: `registerCompositionToolset`.
  - `lib/mcp/tunner_mcp_bootstrap.dart` y `bin/tunner_mcp_server.dart`: soporte de `--toolset=composition` y `toolset:`.
  - Pruebas automatizadas (`test/mcp/a2_us_6_5_composition_toolset_test.dart`, actualización de conteos).
- **Excluido (Out-of-Scope):**
  - Eliminación o cambio de firma de herramientas legacy (`tunner_score_insert_note`, etc.).
  - Modificaciones en la UI de Flutter.

---

## 2. Análisis de Dependencias y Tecnologías

- **Dart / Flutter SDK:** SDK estable del repositorio (`flutter test --no-pub`, `flutter analyze --no-pub`).
- **Dependencias internas:** `MusicalDuration`, `NoteDurationBase`, `TupletRatio`, `SpelledPitch`, `ChordSymbol`, `ChordTrack`, `ScoreSession`.
- **Riesgo Tecnológico:** Ninguna dependencia externa nueva; cero FFI; ejecución 100% Pure Dart.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Reproducción del Defecto (TDD Red)
- [x] Redactar documentación canónica (UC-243, DOC, ADR-0258, PLAN).
- [ ] Crear `test/mcp/a2_us_6_5_composition_toolset_test.dart` verificando el defecto (ausencia de `toolset: 'composition'` y herramientas ergonómicas).

### Paso 2: Capa de Dominio
- [ ] Extender `HierarchicalNote` con `articulation` y `lyric` opcionales.
- [ ] Extender `HierarchicalScore` con `chordTrack` opcional.

### Paso 3: Capa MCP y Bootstrap
- [ ] Implementar `tunner_project_new`, `tunner_part_add`, `tunner_notes_write` y `tunner_chords_write` en `NotationEditorMcpModule` con validación estricta `A2-US-6.4` y `description` en cada parámetro.
- [ ] Implementar `registerCompositionToolset` en `NotationEditorMcpModule` y `ProjectLibraryMcpModule`.
- [ ] Añadir parámetro `toolset` en `TunnerMcpBootstrap.createRegistry` y `--toolset` en `bin/tunner_mcp_server.dart`.

### Paso 4: Pruebas, Verificación y Limpieza
- [ ] Actualizar conteo en `test/mcp/modules/mcp_notation_modules_test.dart`.
- [ ] Ejecutar `dart format`, `flutter analyze --no-pub` y `flutter test --no-pub` hasta 0 errores.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base `b50b5cd` en la rama `audit2/p6/us-6-5-toolset-de-composicion-proyecto-partes-notas`.
- **Mitigación Inmediata:** Reversión mediante `git revert` o uso del perfil por defecto `--toolset=all`.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] `--toolset=composition` reduce drásticamente `tools/list`.
- [ ] Las 4 herramientas ergonómicas operan sobre `ScoreSession` con validación estricta `A2-US-6.4`.
- [ ] Todos los parámetros de las nuevas herramientas tienen `description` no vacía y `camelCase`.
- [ ] Caso de uso de composición completa probado en test.
- [ ] `dart format`, `flutter analyze --no-pub` y `flutter test --no-pub` con 0 errores.
