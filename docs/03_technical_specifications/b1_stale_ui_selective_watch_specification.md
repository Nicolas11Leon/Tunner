# Especificacion Tecnica: Suscripcion selectiva sin UI obsoleta (B1)

## Metadatos del Documento

- **ID del Documento:** `DOC-UI-2026-B1`
- **Titulo Oficial:** Suscripcion selectiva al TunerViewModel mediante records tipados
- **Estado:** Review
- **Fecha de Creacion:** 2026-11-30
- **Ultima Modificacion:** 2026-11-30
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Mantenedor principal de Tunner

---

## 1. Resumen Ejecutivo

La migracion de `context.watch` a `context.select` (PR #399) dejo vistas que leen estado del `TunerViewModel` sin suscribirse a el, de modo que la interfaz mostraba valores obsoletos (por ejemplo, `68 BPM` tras `incrementBpm()`). Esta especificacion define el contrato de suscripcion por vista y su verificacion mediante tests de mutacion.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Un `StatelessWidget` que recibe el ViewModel por parametro y lee `viewModel.bpm` en `build` no registra dependencia alguna: Flutter solo lo reconstruye si su padre lo hace. Tras la migracion, el padre (`TunerScreen`) solo se reconstruia por la lista de selects que declaraba, que no cubria `bpm`, `isPracticeMode`, `isAutoTuneActive` ni otros campos propios de las vistas de workspace.

### 2.2 Fundamento Teorico
Una vista es una funcion `V = f(S)` donde `S` es la proyeccion del estado que lee. La suscripcion correcta reconstruye si y solo si `S_nuevo != S_anterior`. Con records de Dart 3, `==` es estructural campo a campo, por lo que `S` puede declararse como record. No se introducen constantes numericas ni de DSP.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos
- **REQ-01:** Cada campo del ViewModel leido en `build` por una vista debe pertenecer a su proyeccion.
- **REQ-02:** Las proyecciones no incluyen telemetria de alta frecuencia (`frequency`, `noteName`, `cents`, `writtenNoteName`); esta se consume por `telemetryListenable`.
- **REQ-03:** Las proyecciones no incluyen getters que devuelvan colecciones nuevas en cada llamada; se usa `.length` o un valor derivado.
- **REQ-04:** Las vistas de workspace funcionan sin `Provider` en el arbol.
- **REQ-05:** Ningun archivo de la lista de A2-US-1.3 contiene `context.watch<TunerViewModel>()`.

### 3.2 Casos de Borde
- Objetos mutados en sitio (`activeLessonProgress`): se proyecta un valor derivado (`activeLessonTitle`).
- Cambio de instancia del ViewModel en `didUpdateWidget`: el selector reasigna el listener.

---

## 4. Diseno Tecnico

### 4.1 Capa de Dominio
Sin cambios.

### 4.2 Capa de Infraestructura / Datos
Sin cambios.

### 4.3 Capa de Presentacion
- `TunerStateSelector<S>` (`lib/features/workspaces/presentation/tuner_state_selector.dart`).
- `LearningPracticeViewState` / `selectLearningPracticeState` y `ProductionLabViewState` / `selectProductionLabState`.
- `HomeDashboardScreen`: `context.select` sobre record (`referencePitch`, `acousticRigorProfile`, `selectedTemperament`, `hasReport`, `isDronePlaying`, `guidedLessonsCount`, `deviceMatrix`).
- `TunerScreen._subscribeToTunerState`: cinco records por zona (shell, instrumento, afinacion, armonia, sesion).

---

## 5. Criterios de Rendimiento

- Una notificacion del ViewModel que no altera la proyeccion de una vista no la reconstruye. La telemetria de audio no reconstruye `TunerScreen`.
- Coste adicional por notificacion: una construccion de record y una comparacion por vista, sin asignaciones de listas.

---

## 6. Plan de Pruebas y Validacion

- [x] `test/features/workspaces/b1_stale_ui_selective_watch_test.dart`: muta `bpm`, `isPracticeMode` (Aprender, incluido dentro de `TunerScreen`), `isAutoTuneActive` y `referencePitch` (Produccion) y `referencePitch` (Dashboard), verificando el texto visible. Los seis tests fallan sin la correccion.
- [x] `a2_us_1_3_selective_watch_migration_test.dart` sigue vigente.

---

## 7. Referencias Tecnicas

1. Dart language: Records (igualdad estructural).
2. Flutter: `ChangeNotifier`, `ListenableBuilder`; `package:provider` `context.select`.
3. [ADR 0216](../04_adrs/0216_typed_record_selectors_for_tuner_viewmodel_subscriptions.md).
