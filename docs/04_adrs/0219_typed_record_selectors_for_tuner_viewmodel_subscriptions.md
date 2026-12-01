# ADR 0216: Suscripcion selectiva al TunerViewModel mediante records tipados por vista

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Refina:** A2-US-1.3 (migracion de `context.watch<TunerViewModel>()` a suscripcion selectiva, PR #399)

## Contexto

La migracion de A2-US-1.3 sustituyo `context.watch<TunerViewModel>()` por `context.select` en once archivos. La auditoria posterior detecto una regresion de UI obsoleta (B1): las vistas que leen estado del ViewModel sin suscribirse a el dejan de reconstruirse. Casos confirmados:

- `LearningPracticeWorkspaceView` y `ProductionAcousticLabWorkspaceView` son `StatelessWidget` que reciben el ViewModel por parametro y leen `bpm`, `isPracticeMode`, `isAutoTuneActive`, `referencePitch`, etc. sin dependencia reactiva. Con `TunerScreen` en el workspace Aprender, `incrementBpm()` cambiaba `bpm` de 68 a 69 y la pantalla seguia mostrando 68.
- `HomeDashboardScreen` solo seleccionaba `activeInstrument` pero leia `referencePitch`, `acousticRigorProfile`, `selectedTemperament`, `lastReport`, `isDronePlaying`, `availableGuidedLessons` y `audioDeviceMatrixService`.
- La lista de ~28 `context.select` individuales de `TunerScreen` incluia telemetria de alta frecuencia (`frequency`, `noteName`, `cents`, `writtenNoteName`), lo que reconstruia la pantalla completa en cada frame de audio pese a que el readout ya usa `ValueListenableBuilder` sobre `telemetryListenable`.

## Decision

1. Cada vista declara un `typedef` de record de Dart 3 con exactamente los campos de estado que lee, y una funcion `select...State(TunerViewModel)` que lo construye. Los records tienen igualdad estructural, por lo que la reconstruccion ocurre solo cuando cambia algun campo.
2. Las vistas de workspace, que reciben el ViewModel por parametro y deben funcionar sin `Provider` en el arbol, usan el widget `TunerStateSelector<S>` (`addListener` + comparacion `==` de la proyeccion + `setState`). Las pantallas que ya estan bajo `Provider` (`HomeDashboardScreen`, `TunerScreen`) usan `context.select` con records.
3. Reglas para las proyecciones: sin getters que devuelvan colecciones nuevas (se usa `.length` o un booleano derivado), sin objetos mutables en sitio (se proyecta un valor derivado, p. ej. el titulo de la leccion activa en lugar de `activeLessonProgress`), y sin telemetria de alta frecuencia, que se consume exclusivamente mediante `telemetryListenable`.
4. `TunerScreen` agrupa sus selects por zona (shell, instrumento, afinacion, armonia, sesion) en lugar de una lista plana, para que anadir un campo sea una edicion local a una zona.
5. Se mantiene la prohibicion de la cadena `context.watch<TunerViewModel>()` en los once archivos verificados por `a2_us_1_3_selective_watch_migration_test.dart`.

## Consecuencias

- La UI vuelve a reflejar el estado del ViewModel en las tres superficies afectadas, con tests de widget que mutan `bpm`, `isPracticeMode`, `isAutoTuneActive` y `referencePitch` y verifican el texto visible.
- Anadir una lectura nueva del ViewModel en una vista exige anadir el campo a su record; omitirlo reintroduce la regresion. Los tests de mutacion actuan como red de seguridad.
- `availableGuidedLessons.length` en el dashboard calcula la lista en cada notificacion del ViewModel; el coste es despreciable frente a la reconstruccion evitada, pero conviene exponer un contador dedicado si el catalogo crece.
- Los objetos proyectados por identidad (`learnerProfile`, `droneConfig`, `autoTuneConfig`, `workspaceConfiguration`, `recognizedChord`) deben seguir siendo inmutables y reemplazarse en cada cambio (`copyWith`).
