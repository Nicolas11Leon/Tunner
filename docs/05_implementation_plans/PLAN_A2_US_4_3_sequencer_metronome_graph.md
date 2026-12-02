# Plan de Implementacion: Secuenciador Sample-Accurate y Metronomo dentro del Grafo (A2-US-4.3)

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-04-3`
- **Titulo de la Implementacion:** `Secuenciador Sample-Accurate de Partituras y Metronomo Integrados en tunner_audio_engine`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0239_sample_accurate_sequencer_and_metronome.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_4_3_sequencer_metronome_graph.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar dentro del motor de audio nativo C11 (`tunner_audio_engine`) un secuenciador de partituras y un metronomo con precision a nivel de muestra, conectados como fuentes nativas del grafo `miniaudio` (`sources -> tracks -> buses -> master`), gobernados por un transporte unico (`play`, `pause`, `stop`, `seek`, `loop`), compatibles con `TempoMap` en resolucion PPQ 960, transiciones de BPM en `double` sin reinicio de fase ni clics, y enlace FFI limpio en Dart (`NativeSequencerFfi`) con jitter `p99 <= 1.0 ms` verificado en Spike 004.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Documentacion previa obligatoria: Plan, Especificacion Tecnica, ADR `0239`, Caso de Uso `224` y Spike `004` (`spike_004_sequencer_jitter.md`).
  - Pruebas TDD previas en `test/features/audio_synthesizer/a2_us_4_3_sequencer_metronome_test.dart`.
  - Modulo nativo C11 `native/engine/tunner_sequencer.h` y `native/engine/tunner_sequencer.c`.
  - Integracion de `tunner_sequencer` en `tunner_audio_engine.h`, `tunner_audio_engine.c`, `native/engine/CMakeLists.txt` y `hook/build.dart`.
  - Puerto de dominio puro `lib/features/audio_synthesizer/domain/i_sample_accurate_sequencer.dart`, wrapper FFI `lib/features/audio_synthesizer/data/native_sequencer_ffi.dart` y adaptador `lib/features/sheet_music/domain/score_sequencer_adapter.dart` para `HierarchicalScore` + `TempoMap`.
- **Excluido (Out-of-Scope):**
  - Integracion de SoundFont TinySoundFont dentro del motor nativo (historia A2-US-4.4).
  - Retiro de `audioplayers` en pantallas Flutter de presentacion.
  - Modificacion de la interfaz visual del pentagrama o widgets del mezclador.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5` (`dart:ffi`, `package:ffi: ^2.1.3`).
  - Flutter SDK: `3.41.9` (`stable`).
  - Native Assets: `hooks: ^2.0.2`, `code_assets: ^1.2.1`, `native_toolchain_c: ^0.19.2`.
  - Estandar nativo: C11 (`-std=c11 -Wall -Wextra`, `<stdatomic.h>`), integrado en `libtunner_audio_engine` sobre `miniaudio.h` v0.11.21.
- **Riesgo Tecnologico:**
  - Dependencia cruzada potencial entre `features/audio_synthesizer` y `features/sheet_music` que romperia el grafo aciclico (`ARCH-02`).
  - Mitigacion: `NativeSequencerFfi` depende unicamente de `core/domain/theory` (`TempoMap`, `PitchConverter`) y de `domain/i_sample_accurate_sequencer.dart`; `ScoreSequencerAdapter` reside en `features/sheet_music/domain/` consumiendo la abstraccion de dominio `ISampleAccurateSequencer`.
  - Mitigacion de hilo real-time: cero `malloc`/`free`/mutex en `tunner_sequencer_process_block`; doble buffer atomico y colas SPSC lock-free.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Previa y Prueba TDD Base
- [x] Lectura completa de `AGENTS.md`, `plantilla_documentacion.md` y `plantilla_plan_implementacion.md`.
- [x] Crear `PLAN_A2_US_4_3_sequencer_metronome_graph.md`, `DOC_A2_US_4_3_sequencer_metronome_graph.md`, `0239_sample_accurate_sequencer_and_metronome.md`, `224_uc_sample_accurate_sequencer_metronome.md` y `spike_004_sequencer_jitter.md`.
- [x] Escribir el test TDD en `test/features/audio_synthesizer/a2_us_4_3_sequencer_metronome_test.dart`.

### Paso 2: Capa Nativa C11 (`native/engine/`)
- [x] Implementar `native/engine/tunner_sequencer.h` y `native/engine/tunner_sequencer.c` (transporte sample-accurate, `TempoMap` step/linear, metronomo woodblock polifonico sin reinicio de fase, sintetizador polifonico sin clics, colas SPSC y doble buffer).
- [x] Conectar `tunner_sequencer` en `tunner_audio_engine.h`, `tunner_audio_engine.c`, `native/engine/CMakeLists.txt` y `hook/build.dart`.
- [x] Verificar compilacion C11 con `gcc` y `clang` (`-std=c11 -Wall -Wextra`).

### Paso 3: Capa de Dominio, Infraestructura FFI y Adaptador de Partitura
- [x] Crear `lib/features/audio_synthesizer/domain/i_sample_accurate_sequencer.dart`.
- [x] Implementar `lib/features/audio_synthesizer/data/native_sequencer_ffi.dart` con enlace directo al Native Asset de `tunner_audio_engine` e integracion con `TempoMap`.
- [x] Implementar `lib/features/sheet_music/domain/score_sequencer_adapter.dart` para cargar `HierarchicalScore` y su `effectiveTempoMap`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Ejecutar `flutter test test/features/audio_synthesizer/` y validar Spike 004 (`p99 <= 1.0 ms`).
- [x] Ejecutar `flutter test test/core/architecture/`, `dart format`, `flutter analyze` y verificar ausencia de emojis.
- [x] Realizar commit limpio en `audit2/p4/us-4-3-secuenciador-sample-accurate-y-metronomo-dentro` sin abrir PR.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit `6bb7bdf` en `origin/audit2/p4/us-4-2-motor-de-audio-miniaudio-con-grafo`.
- **Mitigacion Inmediata:** Revertir `tunner_sequencer.h/.c`, restaurar `tunner_audio_engine.h/.c`, `CMakeLists.txt` y `hook/build.dart`, y eliminar `native_sequencer_ffi.dart` sin afectar a `tunner_dsp` ni al motor base de `A2-US-4.2`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo y documentacion adheridos a `AGENTS.md`, cero emojis.
- [x] Cero asignaciones dinamicas ni bloqueos en `tunner_sequencer_process_block` y `tunner_engine_render_block`.
- [x] Compilacion C11 limpia con `gcc` y `clang` (`-std=c11 -Wall -Wextra`).
- [x] `flutter analyze`, `dart format`, tests de arquitectura y `flutter test test/features/audio_synthesizer/` al 100%.
- [x] Spike 004 verificado con `p99 <= 1.0 ms` (`<= 48` muestras a 48 kHz).
