# Plan de Implementacion: Limitador Look-Ahead Multibanda Maestro C11 (DSP-08)

## Metadatos del Plan

- **ID del Plan:** `PLAN-F3-DSP08-2026-01`
- **Titulo de la Implementacion:** Limitador Look-Ahead Multibanda Opcional en el Bus Maestro C11
- **Fase del Proyecto:** `Fase 3`
- **Estado:** `Completado`
- **ADR Relacionado:** [0319_dsp08_multiband_master_limiter.md](../04_adrs/0319_dsp08_multiband_master_limiter.md)
- **Documento Funcional Base:** [dsp08_multiband_master_limiter.md](../03_technical_specifications/dsp08_multiband_master_limiter.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar un modo multibanda opt-in de 3 vias (LR4 `250 Hz` / `2500 Hz` con compensacion all-pass en banda baja) en `TunnerMasterLimiter`, compartiendo la ventana look-ahead unica de `5.0 ms` y un guard comun sample-peak, integrado de extremo a extremo desde C11 hasta FFI, dominio, persistencia y panel UI.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Crossover LR4 + AP2 en `double` y 3 bandas look-ahead independientes en `native/engine/`.
  - Comando SPSC `TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND` en `tunner_audio_engine.h` y `tunner_audio_engine_graph.c`.
  - Propiedad `masterLimiterMultibandEnabled` en `AudioDeviceMatrixEntity`, `AudioProfilePresetEntity`, `INativeAudioEnginePort`, `NativeAudioEngineControls`, `StudioAudioDeviceMatrixService` y `AudioHyperPersonalizationPanel`.
  - Pruebas unitarias nativas C11 (con wrappers RT) y pruebas unitarias/arquitectura Flutter.
- **Excluido (Out-of-Scope):**
  - Frecuencias de cruce configurables por el usuario en UI (se mantienen `250 Hz` / `2500 Hz` segun alcance de #655).
  - Cambios al limitador offline en Dart (`OfflineMasterLimiter`).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones:** C11 estandar (`-std=c11 -Wall -Wextra -Werror`), Dart SDK `^3.11.x`, Flutter estable.
- **Riesgo Tecnologico:** Introduce un nuevo comando FFI escalar (`TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND = 38`) sin alterar structs ABI existentes ni agregar asignaciones dinamicas.

---

## 3. Plan Paso a Paso de Ejecucion

### Paso 1: Capa Nativa C11 (`native/engine/`)
- [x] Agregar `TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND = 38` en `tunner_audio_engine.h`.
- [x] Definir `TunnerBiquadD`, `TunnerLimiterCrossover` y `TunnerLimiterBand` en `tunner_audio_engine_internal.h`.
- [x] Implementar diseno de coeficientes LR4/AP2 e inicializacion en `tunner_audio_engine_dsp.c`.
- [x] Implementar procesamiento multibanda + guard comun en `tunner_audio_engine_mix.c` (respetando limite `<= 700` LOC por archivo).
- [x] Conectar comando en `tunner_audio_engine_graph.c` y reconfiguracion de sample rate.

### Paso 2: Capa de Dominio e Infraestructura Dart (`lib/`)
- [x] Extender `AudioDeviceMatrixEntity` y `AudioProfilePresetEntity` con `masterLimiterMultibandEnabled = false` (serializacion retrocompatible).
- [x] Extender `INativeAudioEnginePort`, `NativeAudioEngineFfi`, `NativeAudioEngineControls` y `AudioMatrixNativeControlSynchronizer`.
- [x] Exponer `setMasterLimiterMultiband` en `IStudioAudioDeviceMatrixService` y `StudioAudioDeviceMatrixService`.

### Paso 3: Capa de Presentacion (`lib/core/audio/presentation/`)
- [x] Agregar toggle opt-in para modo multibanda en `AudioHyperPersonalizationPanel`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Compilar libreria nativa con `-Wall -Wextra -Werror` y ejecutar `check_realtime.sh` + nueva suite `multiband_limiter_test.c`.
- [x] Ejecutar `dart format`, `flutter analyze` y pruebas Flutter (incluyendo `arch_2_viewmodel_decomposition_test.dart`).
- [x] Verificar `wc -l <= 700` en todos los archivos modificados/agregados.

---

## 4. Estrategia de Rollback

- **Punto de Restauracion Git:** Commit base de `origin/qa`.
- **Mitigacion Inmediata:** El modo multibanda es opt-in (`false` / `0` por defecto), por lo que deshabilitarlo restaura el camino broadband sin impacto.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a `AGENTS.md` (<= 700 LOC, sin `part`/`part of` nuevos, sin `FLUTTER_TEST` en `lib/`, sin emojis).
- [x] Cero violaciones RT (`malloc`/`free`/locks) en callback de audio.
- [x] Pruebas nativas y Flutter pasando al 100%.
- [x] Documentacion tecnica, UC, ADR y Spike completos.
