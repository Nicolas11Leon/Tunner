# ADR 0214: AcousticTelemetryBus y Coalescencia por Vsync (Auditoria v2 - Fase P1)

- **Estado:** Aprobado
- **Fecha:** 2026-11-30
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) y [PLAN-GLOBAL-AUDIT2-2026-001](../05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Contexto

En `DOC-AUDIT-2026-002` (`UI-01`, `UI-20`) se documento que `TunerViewModel` invocaba `notifyListeners()` de manera sincrona dentro de los cuatro callbacks continuos del pipeline de audio (`onRmsLevelChanged`, `onClarityDetected`, `onAudioWindowCaptured` y `onPitchDetected`, asi como sus rutas equivalentes del `SignalBus` y `_silenceTimer`). A una tasa de ~43 hops por segundo, el arbol completo de `ChangeNotifier` (`MainAppShell`, `TunerScreen`, modales y vistas de workspace) recibia hasta ~172 notificaciones por segundo, anulando el proposito de `telemetryListenable` y generando reconstrucciones redundantes en cada hop.

---

## 2. Decision

1. **Separacion Estricta entre Estado Discreto y Telemetria de Alta Frecuencia (`A2-US-1.1`):**
   - `TunerViewModel` conserva `notifyListeners()` exclusivamente para transiciones discretas iniciadas por el usuario o por configuracion (e.g., `toggleRecording`, `updateBpm`, `setReferencePitch`, `setInstrumentProfile`, `setWorkspace`, `setTemperament`).
   - Ningun callback de audio continuo (`onRmsLevelChanged`, `onClarityDetected`, `onAudioWindowCaptured`, `onPitchDetected`, `_silenceTimer`, `ingestBusAudioPcm`, `ingestBusPitchFrame`, `processChordSamples`) invoca `notifyListeners()`.
   - Los getters sincronos del ViewModel (`frequency`, `cents`, `noteName`, `currentMicRmsLevel`, `lastClarity`, `latestAudioSamples`, `recognizedChord`) se actualizan de forma inmediata para conservar compatibilidad determinista con pruebas unitarias y evaluadores pedagogicos.

2. **Bus Multicanal con Coalescencia por Vsync (`AcousticTelemetryBus`):**
   - Introducir `AcousticTelemetryBus` en `lib/features/tuner/presentation/acoustic_telemetry_bus.dart` con canales `ValueNotifier` tipados e inmutables para:
     - `pitch` (`AcousticPitchTelemetry`: `frequency`, `cents`, `noteName`)
     - `rms` (`double`)
     - `clarity` (`double`)
     - `chord` (`AcousticChordTelemetry`: `chord`, `chromaVector`, `multiToneResult`)
     - `spectrum` (`AcousticSpectrumTelemetry`: `audioSamples`, `chromaVector`, `sampleRateHz`)
     - `snapshot` (`TunerAcousticTelemetry`, expuesto tambien via `TunerViewModel.telemetryListenable`)
   - Cuando existe un arbol de widgets montado con frames habilitados (`WidgetsBinding.instance.rootElement != null && SchedulerBinding.instance.framesEnabled`), todas las actualizaciones dentro de un mismo intervalo de frame se acumulan en buffers pendientes y se publican en una sola pasada durante `SchedulerBinding.instance.scheduleFrameCallback`.
   - En contextos headless o pruebas unitarias sin arbol de widgets montado (o cuando se indica `immediate: true` en cambios discretos como `toggleRecording()`), el bus realiza un volcado sincrono determinista, permitiendo ademas `flushPendingForTest()`.
   - En `dispose()`, el bus cancela cualquier frame callback pendiente mediante `cancelFrameCallbackWithId` y libera los seis `ValueNotifier`.

3. **Igualdad Estructural Determinista (`UI-20`):**
   - `TunerAcousticTelemetry` y los objetos de valor de cada canal implementan `==` y `hashCode` estructurales (con equivalencia segura ante `NaN` y comparacion elemento a elemento en listas) para suprimir notificaciones redundantes cuando los valores no cambian.

---

## 3. Consecuencias

### 3.1 Positivas
- Elimina por completo la cascada de reconstrucciones globales en consumidores `context.watch<TunerViewModel>()` durante captura de audio continua (0 rebuilds del ViewModel general en 43 hops/segundo).
- Limita las actualizaciones reactivas de telemetria a un maximo de una publicacion por vsync por canal, manteniendo coherencia inmediata en getters sincronos y en `test(...)` sin widgets.
- Habilita la migracion incremental de `MainAppShell` (`A2-US-1.2`) y los modales/pantallas (`A2-US-1.3`) a `Selector` y `ValueListenableBuilder`.

### 3.2 Compromisos y Mitigaciones
- `LearningPracticeWorkspaceView` suscribe su tarjeta de lectura tonal, `StrobeTunerWidget` y diagnostico en vivo a `viewModel.telemetryListenable` mediante `ValueListenableBuilder<TunerAcousticTelemetry>` para mantener actualizado el modo Conservatorio Pro sin reconstruir `TunerScreen` ni `MainAppShell` en cada hop.
- Otras vistas y modales que aun usen `context.watch<TunerViewModel>()` completaran su migracion a `Selector` / canales dedicados en `A2-US-1.2` y `A2-US-1.3`.
- Se documenta y valida este contrato mediante `test/features/tuner/a2_us_1_1_acoustic_telemetry_bus_test.dart`.
