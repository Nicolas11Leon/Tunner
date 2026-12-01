# ADR 0220: Propiedad explicita del sintetizador de audio inyectado en los ViewModels

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Refina:** A2-US-1.14 (ciclo de vida de la Consola DJ y dependencias inyectadas), hallazgo I3 (#401)

## Contexto

`StudioCompositionRoot` crea un unico `AudioSynthesizerService` y lo inyecta en `TunerViewModel`, `DjConsoleViewModel` y `MediaVaultViewModel`. El servicio gestiona canales compartidos del motor de audio (`harmonic_drone`, `metronome_click`, `tuning_diapason`, `instrument_note`). Cuando el motor es inyectado, `AudioSynthesizerService.dispose()` detiene esos canales en lugar de liberarlos.

`DjConsoleViewModel.dispose()` y `TunerViewModel.dispose()` invocaban incondicionalmente `_audioSynthesizer.dispose()`. Cerrar la Consola DJ detenia por tanto el dron, el click y el diapason que el afinador seguia usando. El test SYN-39 solo comprobaba `isNotNull` sobre un campo `final`, de modo que no detectaba la regresion.

## Decision

1. Quien crea un recurso es quien lo libera. Los ViewModels reciben el sintetizador inyectado y no lo liberan por defecto.
2. Ambos ViewModels exponen el parametro `ownsSynthesizer` (por defecto `false`) y el getter homonimo. Solo con `ownsSynthesizer: true` llaman a `dispose()` del sintetizador. El composition root conserva la propiedad y lo libera en `StudioCompositionRoot.dispose()`.
3. `AudioSynthesizerService.dispose()` reinicia `isDroneLoopPlaying` e `isDiapasonPlaying`, de modo que el estado reportado coincide con el de los canales detenidos.
4. `AudioSynthesizerService` y `AudioPlaybackService` exponen `ownsEngine` (verdadero solo si crearon su propio motor) para poder verificar la propiedad en pruebas.

## Consecuencias

- Cerrar una vista no interrumpe audio compartido; el test SYN-39 lo verifica observando el canal `harmonic_drone` y `isDroneLoopPlaying` del sintetizador del root tras `djVm.dispose()` y `tunerVm.dispose()`.
- Un llamador que construya un ViewModel con un sintetizador propio debe pasar `ownsSynthesizer: true` o liberarlo por su cuenta (SYN-39b).
- No hay cambio de comportamiento para los ViewModels construidos sin sintetizador (se usa `NoOpAudioSynthesizerService`).
