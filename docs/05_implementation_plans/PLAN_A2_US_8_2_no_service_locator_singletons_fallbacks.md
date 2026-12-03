# Plan de Implementación: A2-US-8.2 Eliminar Service Locator, Singletons y Fallbacks Concretos

## Metadatos del Plan

- **ID del Plan:** `PLAN-A2-ARCH-2026-82`
- **Título de la Implementación:** `A2-US-8.2: Eliminar service locator, singletons y fallbacks concretos (#375)`
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0274](../04_adrs/0274_typed_di_over_service_locator_and_singletons.md)
- **Documento Funcional Base:** [DOC-ARCH-2026-82](../03_technical_specifications/DOC_A2_US_8_2_no_service_locator_singletons_fallbacks.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Eliminar las lecturas de `StudioCompositionRoot` desde presentación (`ARCH-03`), llevar a `0` las 23 violaciones `presentation -> infrastructure` (`ARCH-04`), suprimir fallbacks concretos en `MainAppShell` y widgets (`ARCH-05`), y eliminar los singletons `factory` ocultos en `lib/` (`ARCH-06`), inyectando `root.patchbayService` de forma explícita.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Test TDD arquitectónico `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart`.
  - Eliminación de singletons `factory` en `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService`.
  - Refactorización de `lib/main.dart`, `lib/app/studio_composition_root.dart`, `lib/features/navigation/presentation/main_app_shell.dart`, `lib/features/modular_rack/presentation/modular_studio_rack_view.dart`, `lib/features/dj_console/presentation/dj_console_modal.dart` y los archivos con deuda `ARCH-04` en `core/audio/presentation/` y `features/*/presentation/`.
  - Actualización de `test/core/architecture/import_graph/architecture_debt_allowlist.dart` (0 entradas `ARCH-04`) y tests afectados por inyección explícita.
- **Excluido (Out-of-Scope):**
  - Resolución de deuda `ARCH-09` (`dart:isolate` en dominio) y `ARCH-02` (SCCs de features), cubiertas en historias separadas.
  - Creación de archivos `part` / `part of`.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x` (estable).
  - Flutter SDK: estable del entorno.
  - `provider`: inyección tipada en árbol de widgets sin `StudioCompositionRoot` expuesto a features.
- **Riesgo Tecnológico:**
  - Introduce dependencias nativas o FFI: No.
  - Afecta el rendimiento del bucle principal de Flutter: No; mejora determinismo de instancias y memoria.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio y Pruebas TDD
- [x] Redactar caso de uso, especificación técnica, ADR y plan.
- [ ] Crear test TDD `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart` verificando fallo inicial por `ARCH-03..06`.

### Paso 2: Capa de Infraestructura / Datos (Eliminación de Singletons y Composition Root)
- [ ] Eliminar `_instance` y `factory ... => _instance` en `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService`.
- [ ] Actualizar `StudioCompositionRoot` para inyectar `patchbayService` y `logger` explícitamente a ViewModels/servicios y exponer puertos tipados.

### Paso 3: Capa de Presentación (Puertos Tipados y Cero `ARCH-04`)
- [ ] Actualizar `lib/main.dart` para proveer puertos de dominio y ViewModels tipados en `MultiProvider`.
- [ ] Tipar `core/audio/presentation/` (`panels/*.dart`, `studio_master_hardware_console_widget.dart`, `studio_master_meter_mini_pill_widget.dart`) contra `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService` e `IStudioLogger`.
- [ ] Eliminar `StudioCompositionRoot`, imports `infrastructure/` y fallbacks concretos en `main_app_shell.dart`, `modular_studio_rack_view.dart`, `dj_console_modal.dart`, `dj_console_view_model.dart`, `dj_track_loader_modal.dart`, `media_vault_viewmodel.dart`, `multitask_master_console_widget.dart`, `rack_unit_card.dart`, `score_import_tab_view.dart`, `composition_workspace_controller.dart` y `dj_deck_patchbay_bridge.dart`.
- [ ] Vaciar entradas `ARCH-04` en `architecture_debt_allowlist.dart`.

### Paso 4: Pruebas, Verificación y Limpieza
- [ ] Actualizar tests que dependían del singleton implícito de `StudioPatchbayRoutingService()`.
- [ ] Ejecutar `dart format` sobre archivos `.dart` modificados/creados.
- [ ] Ejecutar `flutter analyze --no-pub` (0 issues).
- [ ] Ejecutar `flutter test --no-pub test/core/architecture/ test/features/navigation/ test/features/modular_rack/ test/features/tuner/ test/mcp/` al 100%.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit `dccfa69` en rama `qa`.
- **Mitigación Inmediata:** Reversión atómica del commit único de la historia `#375` si surgiera regresión en el árbol de providers.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido estrictamente a [AGENTS.md](../../AGENTS.md).
- [ ] `a2_us_8_2_no_service_locator_or_fallbacks_test.dart` e `import_graph_architecture_test.dart` en verde con 0 deuda `ARCH-04`.
- [ ] `flutter analyze --no-pub` con 0 issues.
- [ ] Todas las suites requeridas pasando al 100%.
- [ ] Commit único limpio en `/tmp/tunner-wt-8-2`.
