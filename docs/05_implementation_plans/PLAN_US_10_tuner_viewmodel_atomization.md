# Plan de Implementación: Atomización de TunerViewModel (US-10)

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-S1-TUNER-2026-010`
- **Título de la Implementación:** `Atomización de TunerViewModel en Controladores Cohesivos <= 700 LOC`
- **Fase del Proyecto:** `Fase S1 (#277)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0275](../04_adrs/0275_tuner_viewmodel_controller_decomposition.md)
- **Documento Funcional Base:** [DOC_US_10_tuner_viewmodel_atomization.md](../03_technical_specifications/DOC_US_10_tuner_viewmodel_atomization.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Refactorizar `lib/features/tuner/presentation/tuner_viewmodel.dart` (`3,931` LOC) extrayendo `TunerVmContext` y controladores cohesivos bajo `lib/features/tuner/presentation/controllers/` de modo que tanto `tuner_viewmodel.dart` como cada controlador queden `<= 700` LOC, preservando al 100% la API pública y cumpliendo todas las compuertas de arquitectura.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/tuner/presentation/tuner_viewmodel.dart`
  - `lib/features/tuner/presentation/controllers/tuner_vm_context.dart`
  - `lib/features/tuner/presentation/controllers/tuner_audio_dsp_controller.dart`
  - `lib/features/tuner/presentation/controllers/tuner_calibration_instrument_controller.dart`
  - `lib/features/tuner/presentation/controllers/tuner_metronome_practice_controller.dart`
  - `lib/features/tuner/presentation/controllers/tuner_score_workspace_controller.dart`
  - `lib/features/tuner/presentation/controllers/tuner_preferences_persistence_controller.dart`
  - `test/features/tuner/us_10_tuner_viewmodel_atomization_test.dart`
  - Documentación canónica (`UC-260`, `DOC-US-10`, `ADR-0275`, `PLAN-US-10`).
- **Excluido (Out-of-Scope):**
  - Cambios en widgets de UI (`tuner_screen.dart`, modales), capa de dominio o capa de infraestructura.
  - Modificación de `tuner_calibration_and_drone_helper.dart`, `PracticeRecorderController`, `ScoreEditorController` o `VocalPedagogyController`.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK y Flutter SDK actuales del workspace (sin nuevas dependencias en `pubspec.yaml`).
- **Riesgo Tecnológico:**
  - No introduce dependencias nativas ni FFI.
  - Riesgo principal: ciclos de importación entre controladores o ruptura de firmas públicas. Mitigación: `TunerVmContext` con callbacks desacoplados y verificación mediante `test/core/architecture/`.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Contexto Compartido (`TunerVmContext`)
- [x] Crear `tuner_vm_context.dart` con el estado mutable compartido, dependencias inyectadas, controladores externos y callbacks cruzados (`<= 700` LOC).

### Paso 2: Extracción de Controladores Cohesivos
- [x] Crear `tuner_audio_dsp_controller.dart` (`<= 700` LOC).
- [x] Crear `tuner_calibration_instrument_controller.dart` (`<= 700` LOC).
- [x] Crear `tuner_metronome_practice_controller.dart` (`<= 700` LOC).
- [x] Crear `tuner_score_workspace_controller.dart` (`<= 700` LOC).
- [x] Crear `tuner_preferences_persistence_controller.dart` (`<= 700` LOC).

### Paso 3: Fachada `TunerViewModel`
- [x] Refactorizar `tuner_viewmodel.dart` (`<= 700` LOC) delegando al contexto y los controladores, preservando 100% de la API pública, `notifyListeners()` y `dispose()`.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Crear `test/features/tuner/us_10_tuner_viewmodel_atomization_test.dart`.
- [x] Ejecutar `dart format` sobre todos los archivos `.dart` creados/modificados.
- [x] Ejecutar `flutter analyze --no-pub` con 0 issues.
- [x] Ejecutar `flutter test --no-pub test/features/tuner/ test/core/architecture/ test/features/navigation/ test/mcp/` al 100%.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama `refactor/us-10-atomize-tuner-viewmodel` (integrado desde `qa`).
- **Mitigación Inmediata:** Reversión limpia con `git reset --hard HEAD` sobre el worktree `/tmp/tunner-wt-277` sin afectar la rama principal.

---

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md).
- [x] `tuner_viewmodel.dart` y cada controlador en `controllers/` con `<= 700` LOC y cero `part`/`part of`.
- [x] Cero violaciones `ARCH-02`, `ARCH-03` y `ARCH-04`.
- [x] `flutter analyze --no-pub` con 0 issues y suites de pruebas pasando al 100%.
- [x] Documentación técnica, caso de uso, ADR y plan redactados.
