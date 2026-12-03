# Plan de Implementación: Atomización de God Classes Restantes (ARCH-10)

## Metadatos del Plan

- **ID del Plan:** `PLAN-F8-ARCH10-2026-084`
- **Título de la Implementación:** Atomización de Shells, Workspaces, DJ Console y Módulos MCP <= 700 LOC
- **Fase del Proyecto:** Fase 8 (`A2-US-8.4` / `#377`)
- **Estado:** Completado
- **ADR Relacionado:** [0269_god_classes_atomization_arch10.md](../04_adrs/0269_god_classes_atomization_arch10.md)
- **Documento Funcional Base:** [DOC_A2_US_8_4_god_classes_atomization.md](../03_technical_specifications/DOC_A2_US_8_4_god_classes_atomization.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Refactorizar todas las *god classes* objetivo para que ningún archivo o clase involucrada supere las `700` LOC, sin alterar APIs públicas, `Key(...)` de widgets ni nombres/contratos de herramientas MCP.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/navigation/presentation/main_app_shell.dart`
  - `lib/features/workspaces/presentation/composition_notation_workspace_view.dart`
  - `lib/core/design_system/organisms/studio_desktop_app_shell.dart`
  - `lib/features/dj_console/presentation/dj_console_view_model.dart`
  - `lib/features/dj_console/presentation/dj_studio_workstation_view.dart`
  - Todos los archivos en `lib/mcp/modules/*.dart` (17 módulos > 700 LOC).
- **Excluido (Out-of-Scope):**
  - `tuner_viewmodel.dart` (cubierto por `#277` US-10).
  - Archivos `*painter*.dart` (exentos por `#377`).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK y Flutter SDK actuales del workspace (`/tmp/tunner-wt-8-4`).
  - Cero nuevas dependencias externas o nativas.
- **Riesgo Tecnológico:**
  - Bajo: refactorización estructural preservando contratos. Riesgo principal: romper `Key(...)` o imports en tests existentes; mitigado ejecutando toda la suite tras cada bloque.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Test de Arquitectura (Test Primero)
- [x] Crear `test/core/architecture/a2_us_8_4_god_classes_loc_test.dart` validando `<= 700` LOC.

### Paso 2: Atomización de Módulos MCP (`lib/mcp/modules/`)
- [x] Atomizar `notation_editor_mcp_module.dart` (3858 LOC) en submódulos cohesivos.
- [x] Atomizar `core_audio_mcp_module.dart`, `instruments_mcp_module.dart`, `synth_drone_mcp_module.dart`, `dj_mixer_mcp_module.dart`, `importers_omr_mcp_module.dart`.
- [x] Atomizar el resto de módulos en `lib/mcp/modules/*.dart` que superen 700 LOC (`project_library`, `ear_training`, `persistence_shell`, `pedagogy_eval`, `vault_recorder`, `tuner_acoustic`, `harmony_chords`, `workspace_fs`, `modular_rack`, `autotune_metronome`, `dsl_terminal`).

### Paso 3: Atomización de Shells, Workspaces y DJ Console
- [x] Atomizar `studio_desktop_app_shell.dart` (2033 LOC).
- [x] Atomizar `main_app_shell.dart` (2827 LOC).
- [x] Atomizar `composition_notation_workspace_view.dart` (2114 LOC).
- [x] Atomizar `dj_console_view_model.dart` (1878 LOC).
- [x] Atomizar `dj_studio_workstation_view.dart` (2210 LOC).

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Formatear únicamente archivos creados/modificados (`dart format`).
- [x] Ejecutar `flutter analyze --no-pub` (`No issues found!`).
- [x] Ejecutar `flutter test --no-pub test/core/architecture/ test/mcp/ test/features/navigation/ test/features/workspaces/ test/features/dj_console/`.
- [x] Commit local en `/tmp/tunner-wt-8-4`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama `audit2/p8/us-8-4-atomizar-god-classes-restantes-shell-workspace`.
- **Mitigación Inmediata:** Reversión por archivo o `git checkout -- <archivo>` ante cualquier regresión.

---

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido estrictamente a `AGENTS.md`.
- [x] `a2_us_8_4_god_classes_loc_test.dart` pasando al 100%.
- [x] `flutter analyze --no-pub` sin issues.
- [x] Suites de prueba de arquitectura, MCP, navegación, workspaces y DJ Console pasando al 100%.
- [x] Documentación técnica, caso de uso y ADR completos.
