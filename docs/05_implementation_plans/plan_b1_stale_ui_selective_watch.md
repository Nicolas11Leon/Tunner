# Plan de Implementacion: Correccion de UI obsoleta por suscripcion selectiva (B1)

## Metadatos del Plan

- **ID del Plan:** `PLAN-F4-UI-2026-B1`
- **Titulo de la Implementacion:** Correccion de la regresion de UI obsoleta introducida por la migracion a `context.select` (PR #399)
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR 0216](../04_adrs/0216_typed_record_selectors_for_tuner_viewmodel_subscriptions.md)
- **Documento Funcional Base:** [Especificacion tecnica B1](../03_technical_specifications/b1_stale_ui_selective_watch_specification.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Garantizar que `LearningPracticeWorkspaceView`, `ProductionAcousticLabWorkspaceView`, `HomeDashboardScreen` y `TunerScreen` se reconstruyan cuando cambia el estado del `TunerViewModel` que leen, sin reintroducir `context.watch<TunerViewModel>()` ni reconstrucciones por telemetria de alta frecuencia.

### 1.2 Limites del Alcance
- **Incluido:**
  - Widget `TunerStateSelector<S>` y records tipados por vista.
  - Suscripcion del dashboard a los campos que lee.
  - Eliminacion de `frequency`, `noteName`, `cents` y `writtenNoteName` de los selects de `TunerScreen` y agrupacion por zonas.
  - Tests de widget de regresion.
- **Excluido:**
  - Cambios en el ViewModel, en el dominio o en el audio.
  - Otras vistas ya correctas (`CompositionNotationWorkspaceView`).

---

## 2. Analisis de Dependencias y Tecnologias

- Dart SDK `^3.x` (records con igualdad estructural), Flutter estable, `provider` ya presente. Sin dependencias nuevas.
- **Riesgo Tecnologico:** sin FFI. Reduce el trabajo del bucle principal al excluir telemetria de los selects.

---

## 3. Plan Paso a Paso de Ejecucion

### Paso 1: Capa de Dominio
- [x] Sin cambios (no se modifica `lib/domain`).

### Paso 2: Capa de Infraestructura / Datos
- [x] Sin cambios.

### Paso 3: Capa de Presentacion
- [x] `TunerStateSelector<S>` con comparacion de proyeccion por `==`.
- [x] Records `LearningPracticeViewState` y `ProductionLabViewState` y sus selectores.
- [x] Select por record en `HomeDashboardScreen`.
- [x] Selects por zona en `TunerScreen` sin telemetria.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Tests que mutan `bpm`, `isPracticeMode`, `isAutoTuneActive` y `referencePitch` y fallan sin la correccion.
- [ ] `flutter analyze --no-fatal-infos` sin hallazgos.
- [ ] `flutter test` de `test/features/tuner`, `workspaces` y `navigation` en verde.

---

## 4. Estrategia de Rollback

- **Punto de Restauracion Git:** `origin/qa` previo a la rama `fix/b1-stale-ui-selective-watch`.
- **Mitigacion Inmediata:** revertir el merge; las vistas vuelven al comportamiento previo (UI obsoleta conocida). Alternativa de contingencia: envolver las vistas en `ListenableBuilder(listenable: viewModel)`.

---

## 5. Criterios de Aceptacion

- [ ] Codigo adherido a [AGENTS.md](../../AGENTS.md).
- [ ] Cero busy-waiting.
- [ ] Pruebas pasando al 100%.
- [x] Documentacion tecnica y ADR redactados.
- [ ] Aprobacion explicita del mantenedor principal.
