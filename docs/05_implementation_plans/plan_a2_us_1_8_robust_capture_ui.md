# Plan de Implementacion: A2-US-1.8 Captura robusta, permisos visibles y errores de isolate

- **Estado:** Implementado
- **Fecha:** 2026-11-30
- **Origen:** auditoria forense v2, hallazgos B3 e I5 de la revision de #397

## 1. Objetivo

Garantizar que un fallo de captura (permiso de microfono denegado, error de arranque, caida o handshake fallido del Isolate DSP) llegue al usuario y deje el afinador en estado no escuchando, sin excepciones sin capturar.

## 2. Alcance

1. `StudioAudioInputEngine.startCapture` relanza `MicrophonePermissionDeniedException` y `AudioCaptureStartupException`; el resto de errores se envuelve en `AudioCaptureStartupException`.
2. `PitchDetectorService`: el arranque del worker espera el handshake con `handshakeTimeout` configurable, ignora eventos de generaciones obsoletas y no consume reintentos por eventos duplicados de `onError`/`onExit`.
3. `TunerViewModel.toggleRecording` captura el error, deja `isRecording = false` y expone `lastCaptureErrorMessage` y `clearCaptureErrorMessage`.
4. `EssentialTunerPanel` y `TunerScreen` muestran un banner de error descartable. El banner se suscribe de forma selectiva (`TunerStateSelector`, ADR 0219) porque un error de captura no altera la telemetria acustica y el panel solo se reconstruye con cambios de telemetria.

## 3. Verificacion

- `test/features/tuner/a2_us_1_8_robust_capture_permissions_and_isolate_test.dart`: ejecuta el `StudioAudioInputEngine` real con un grabador sin permiso, y el flujo ViewModel y panel hasta el banner visible. El test de UI corre `toggleRecording` con `tester.runAsync` porque el servicio crea un Isolate real cuyos mensajes no avanzan con el reloj falso de `testWidgets`.
- `flutter analyze` sin hallazgos; suites `test/features/tuner` y `test/features/workspaces` en verde.

## 4. Riesgos y deuda

- La constante del timeout de handshake (3 s por defecto) debe derivarse formalmente de la latencia de `Isolate.spawn` medida en hardware de gama baja.
- El reenvio del sample rate al worker tras un reinicio por caida queda cubierto por US-1.9.
