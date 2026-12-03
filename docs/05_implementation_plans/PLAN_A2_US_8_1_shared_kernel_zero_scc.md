# Plan de Implementación: Shared Kernel `core/music_domain` y Ruptura de Ciclos (`ARCH-02`)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P8-MUSIC-DOMAIN-2026-001`
- **Título de la Implementación:** `Extracción de core/music_domain y eliminación de SCCs de archivo y dominio (A2-US-8.1)`
- **Fase del Proyecto:** `Fase 8 — Arquitectura y Deuda Técnica`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [0272_shared_kernel_core_music_domain_zero_scc.md](../04_adrs/0272_shared_kernel_core_music_domain_zero_scc.md)
- **Documento Funcional Base:** [DOC_A2_US_8_1_shared_kernel_zero_scc.md](../03_technical_specifications/DOC_A2_US_8_1_shared_kernel_zero_scc.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Consolidar los primitivos musicales compartidos en `lib/core/music_domain/`, reubicar `tunner_project_package_transfer.dart` en `features/project_format/domain/`, y eliminar el 100% de las Componentes Fuertemente Conexas (Tarjan SCC) a nivel de archivo y de capa `domain/`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Creación de `lib/core/music_domain/` con `note_entity.dart`, `score_tree.dart`, `mixer_track_entity.dart`, `song_package_entity.dart`, `temperament_engine.dart`, `mcleod_pitch_method.dart` y `music_domain.dart`.
  - Movimiento de `tunner_project_package_transfer.dart` a `lib/features/project_format/domain/`.
  - Ruptura de los 3 `fileSccs` en `ear_training`, `exercise_generator` y `pedagogy_profiles`.
  - Ruptura del ciclo `domain/` remanente (`tuner_session_ports.dart` a `presentation/`, `harmonic_series_analyzer.dart` desacoplado de `offline_pitch_contour_analyzer.dart`).
  - Limpieza de `architecture_debt_allowlist.dart` y test TDD `a2_us_8_1_shared_kernel_and_zero_scc_test.dart`.
- **Excluido (Out-of-Scope):**
  - Atomización de `TunerViewModel` y desacoplamiento de los 40+ modales de `presentation/` (corresponde a `A2-US-8.4`).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable oficial
- **Riesgo Tecnológico:**
  - Cero dependencias nuevas ni código nativo FFI.
  - Riesgo bajo de regresiones de compilación mitigado mediante re-exports de compatibilidad y verificación con `flutter analyze --no-pub` y `flutter test`.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Pruebas Primero (TDD)
- [ ] Redactar `test/core/architecture/a2_us_8_1_shared_kernel_and_zero_scc_test.dart` validando existencia y pureza de `core/music_domain/`, movimiento de `tunner_project_package_transfer.dart`, `fileSccs = 0` y `domain/` SCC = 0.

### Paso 2: Capa de Dominio (`core/music_domain/` y Ruptura de Ciclos)
- [ ] Crear `lib/core/music_domain/` con las entidades canónicas y barrel `music_domain.dart`.
- [ ] Mantener re-exports en `features/*/domain/` y actualizar imports inter-feature en `lib/`.
- [ ] Mover `tunner_project_package_transfer.dart` a `lib/features/project_format/domain/` y actualizar callers.
- [ ] Resolver los 3 `fileSccs` y el ciclo `domain/` de `tuner` / `acoustic_lab` / `instrument` / `guided_lessons`.

### Paso 3: Limpieza de Allowlist y Verificación
- [ ] Vaciar `kAllowlistedFileSccs` en `test/core/architecture/import_graph/architecture_debt_allowlist.dart`.
- [ ] Ejecutar `dart format` sobre los archivos modificados/creados.
- [ ] Ejecutar `flutter analyze --no-pub` (`No issues found!`).
- [ ] Ejecutar suites de pruebas de arquitectura y features afectados.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama `qa` previo a `audit2/p8/us-8-1-shared-kernel-core-music-domain`.
- **Mitigación Inmediata:** Reversión atómica del commit en la rama de trabajo sin afectar `qa`.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido estrictamente a [AGENTS.md](../../AGENTS.md) (sin `part` / `part of`).
- [ ] `fileSccs == 0` y `domain/` Tarjan SCC `== 0`.
- [ ] `flutter analyze --no-pub` sin advertencias.
- [ ] Suites de prueba pasando al 100%.
- [ ] Documentación técnica, caso de uso y ADR redactados.
