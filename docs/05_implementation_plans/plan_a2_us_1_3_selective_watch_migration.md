# Plan de Implementacion: A2-US-1.3 Migracion de Watch de ViewModel Completo a Selector Selectivo en Modales y Pantallas

- **ID del Plan:** `PLAN-A2-US-1.3-2026-001`
- **Título de la Implementación:** Migración de `context.watch<TunerViewModel>()` a `context.select` y `context.read` en 11 modales y pantallas críticas
- **Fase del Proyecto:** Fase 2 / Post-v1.0 Hardening (Auditoría Forense v2, UI-15)
- **Estado:** En Progreso
- **ADR Relacionado:** `docs/04_adrs/0001_in_process_isolate_clock_and_dsp_pipeline.md`
- **Documento Funcional Base:** `docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Eliminar el antipatrón de rendimiento `context.watch<TunerViewModel>()` en 11 modales y pantallas clave de la aplicación para evitar reconstrucciones masivas e innecesarias de la interfaz gráfica a la frecuencia de audio (~43 Hz / 170 rebuilds por segundo), reduciendo el jank global y optimizando la fluidez a 60/120 FPS.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  1. `lib/features/drone/presentation/harmonic_drone_modal.dart`
  2. `lib/features/score_editor/presentation/score_editor_modal.dart`
  3. `lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart`
  4. `lib/features/guided_lessons/presentation/guided_lessons_modal.dart`
  5. `lib/features/tuner/presentation/temperament_selector_modal.dart`
  6. `lib/features/tuner/presentation/concert_pitch_selector_modal.dart`
  7. `lib/features/pedagogy_profiles/presentation/learner_profile_selector_modal.dart`
  8. `lib/features/practice_recorder/presentation/practice_recording_player_modal.dart`
  9. `lib/features/practice_recorder/presentation/practice_recorder_dock.dart`
  10. `lib/features/navigation/presentation/home_dashboard_screen.dart`
  11. `lib/features/tuner/presentation/tuner_screen.dart`
  12. `test/features/tuner/a2_us_1_3_selective_watch_migration_test.dart` (NUEVO)
- **Excluido (Out-of-Scope):**
  - Modificación de otros viewmodels o componentes ajenos a estos 11 archivos estricta y disjuntamente particionados.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable (`/home/nicomania11/desarrollo/flutter/bin/flutter`)
  - Provider: `^6.x` (`context.select`, `context.read`)
- **Riesgo Tecnológico:**
  - Ninguno. Utiliza patrones estándar de Provider sin introducir dependencias nativas nuevas.

---

## 3. Plan Paso a Paso de Ejecución

1. Redacción del Plan de Implementación y Documentación Técnica (cumpliendo plantillas canónicas).
2. Creación del test unitario / de widgets `test/features/tuner/a2_us_1_3_selective_watch_migration_test.dart` verificando estática y dinámicamente el conteo de rebuilds (`buildCount`).
3. Migración sistemática de cada uno de los 11 archivos de `lib/` para reemplazar `context.watch<TunerViewModel>()` por `context.read<TunerViewModel>()` y `context.select`.
4. Ejecución de `dart format`, `flutter analyze` y `flutter test` en modo estricto.
5. Commit, Push y apertura de Pull Request hacia `qa`.

---

## 4. Estrategia de Rollback
- Reversión mediante Git (`git checkout origin/qa -- lib/`) en caso de fallo en compilación o pruebas.

---

## 5. Criterios de Aceptación (Definition of Done)
- Cero ocurrencias de `context.watch<TunerViewModel>()` en los 11 archivos designados.
- Cero ocurrencias de emojis en todo el código y documentación.
- Análisis estricto sin errores ni advertencias (`flutter analyze --no-pub`).
- Pruebas pasando al 100% incluyendo conteo de reconstrucciones en 0 para cambios ajenos y 1 para cambios propios.
