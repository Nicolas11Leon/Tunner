# Plan de Implementacion - I3/I4: Propiedad del Sintetizador, Bucle del Vumetro y ADR Duplicado

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-AUDIO-2026-109`
- **Titulo de la Implementacion:** `Propiedad explicita del sintetizador inyectado (I3, #401); ciclo de vida y balistica del bucle del vumetro maestro (I4, #403); renumeracion del ADR 0216 duplicado`
- **Fase del Proyecto:** `Fase P1 (Estabilidad y Rendimiento - Auditoria v2)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR 0220](../04_adrs/0220_explicit_ownership_of_injected_audio_synthesizer.md)
- **Documento Funcional Base:** [Spike 004: Balistica del Vumetro Maestro](../spikes/004_master_vu_meter_ballistics_and_loop_lifecycle.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Impedir que cerrar la Consola DJ o el afinador detenga el audio compartido del composition root (I3), y restaurar el contrato del bucle del vumetro maestro: respetar `headless`, no mantenerse vivo por la grabacion, no emitir eventos redundantes, no anexar muestras tras iniciar la parada y documentar sus constantes (I4).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `DjConsoleViewModel`, `TunerViewModel`: parametro y getter `ownsSynthesizer`.
  - `AudioSynthesizerService`, `AudioPlaybackService`: getter `ownsEngine`; reinicio de flags en `dispose`.
  - `StudioAudioDeviceMatrixService`, `StudioStereoLevelMeterData`: ciclo de vida, igualdad por valor y constantes derivadas.
  - `StrobeTunerWidget`: reinicio de `_lastTick` e import relativo.
  - Renumeracion del ADR `0216_typed_record_selectors...` a `0219`.
- **Excluido (Out-of-Scope):**
  - Cambios de ballistica audible (el factor 0.85 se conserva).
  - Otros hallazgos de la auditoria.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:** sin cambios; Dart y Flutter del canal estable ya fijados en `pubspec.yaml`.
- **Riesgo Tecnologico:** no introduce FFI ni dependencias. Reduce trabajo del hilo principal (menos temporizadores y eventos).

---

## 3. Plan Paso a Paso de Ejecucion

### Paso 1: Capa de Dominio
- [x] `StudioStereoLevelMeterData` con `==` y `hashCode`.

### Paso 2: Capa de Infraestructura / Datos
- [x] `StudioAudioDeviceMatrixService._startMeterLoop` retorna en `headless`; la grabacion ya no inicia ni sostiene el bucle; el tick emite solo si hay cambio.
- [x] `stopMasterRecording` baja la bandera antes del `await`.
- [x] Constantes `_meterTickPeriod`, `_meterRmsDecayPerTick`, `_meterPeakDecayDbPerTick`, `_meterSilenceThreshold`, `_meterPeakFloorDb`, `_meterPeakSettledDb` con derivacion (Spike 004).
- [x] `AudioSynthesizerService.dispose` reinicia flags; `ownsEngine` en servicios de audio.

### Paso 3: Capa de Presentacion
- [x] `DjConsoleViewModel`/`TunerViewModel` no liberan el sintetizador inyectado salvo `ownsSynthesizer: true`.
- [x] `StrobeTunerWidget` reinicia `_lastTick` en `initState` y al detenerse; import relativo.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] SYN-39/SYN-54 reescritos (a2_us_1_14): verifican el dron compartido tras `djVm.dispose()` y `tunerVm.dispose()` y `ownsEngine`; SYN-39b cubre `ownsSynthesizer: true`.
- [x] `test/core/audio/i4_master_meter_loop_lifecycle_test.dart` nuevo.
- [x] ADR duplicado: renumerado a 0219 con referencias cruzadas actualizadas; sin otros duplicados.
- [x] `flutter analyze --no-fatal-infos` y suites `test/core/audio`, `test/features/dj_console`, `test/features/tuner`, `test/app`.

---

## 4. Estrategia de Rollback

- **Punto de Restauracion Git:** `origin/qa` previo al merge de este lote.
- **Mitigacion Inmediata:** revertir el commit correspondiente; los cambios son independientes por hallazgo.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido a [AGENTS.md](../../AGENTS.md).
- [x] Sin busy-waiting; el bucle del vumetro se detiene en silencio y en headless.
- [x] Pruebas nuevas fallan sin la correccion y pasan con ella.
- [x] ADR 0220, ADR 0219 renumerado y Spike 004 redactados.
- [ ] Aprobacion explicita del creador/mantenedor principal.
