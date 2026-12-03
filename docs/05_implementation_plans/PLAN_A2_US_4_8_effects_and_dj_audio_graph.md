# Plan de Implementacion: Efectos DSP y Consola DJ sobre el Grafo de Audio (A2-US-4.8)

- **ID del Plan:** `PLAN-FASE4-DJ-FX-2026-A2-US-4-8`
- **Titulo de la Implementacion:** `Integracion de Efectos DSP (Biquad, Sinc, WSOLA, Freeverb 8+4, Convolucion FFT) y Consola DJ Real-Time sobre el Grafo de Audio`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR 0241](../04_adrs/0241_audio_graph_effects_and_dj_dsp.md)
- **Documento Funcional Base:** [DOC_A2_US_4_8_effects_and_dj_audio_graph.md](../03_technical_specifications/DOC_A2_US_4_8_effects_and_dj_audio_graph.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Llevar todos los efectos de audio DSP y el procesamiento de la Consola DJ (EQ de 3 bandas, kills, filtro bipolar, delay, reverb, key-lock WSOLA, remuestreo sinc, bypass sin clics, fader en dB y `loop: false` por defecto) directamente al grafo pull nativo C11 (`tunner_audio_engine`) y a los procesadores de dominio/presentacion en `lib/features/dj_console/`, eliminando codigo muerto, filtros sin estado y efectos no audibles en vivo.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Modulo C11 `native/engine/tunner_dj_fx.h` y `native/engine/tunner_dj_fx.c` e integracion en `tunner_audio_engine.h/.c`, `hook/build.dart` y `native/engine/CMakeLists.txt`.
  - Actualizacion de `lib/core/audio/domain/reverb/schroeder_reverb_engine.dart` (8 combs + 4 all-pass) e `ir_convolution_processor.dart` (convolucion particionada por FFT $O(N \log M)$).
  - Extensiones FFI en `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`.
  - Conexion completa en `lib/features/dj_console/` (`DjAudioProcessor`, `DjDeckAudioService`, `DjPerformanceOrchestrator`, `DjConsoleViewModel`, `DjVerticalChannelStrip`, `DjStudioWorkstationView`) incluyendo `loop: false` y fader en dB.
  - Pruebas integrales en `test/features/dj_console/a2_us_4_8_dj_effects_graph_test.dart`.
- **Excluido (Out-of-Scope):**
  - Cambios de protocolo MCP o refactorizacion de modulos ajenos a `dj_console`, `audio_synthesizer` y `core/audio/domain/reverb`.
  - Apertura de Pull Request (se realiza solo commit local en la rama asignada).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Compilador C11 (`gcc` 13.3.0 / `clang` 18.1.3) via Dart Native Assets (`hooks`, `code_assets`, `native_toolchain_c`).
  - Dart SDK `^3.11.x` y Flutter SDK estable del repositorio.
  - Cero nuevas dependencias externas en `pubspec.yaml`; FFT, WSOLA, Sinc, Freeverb y Biquads implementados de forma autocontenida en C11 y Pure Dart.
- **Riesgo Tecnologico:**
  - Introduce codigo nativo C11 adicional en `native/engine/tunner_dj_fx.c`, validado con `-Wall -Wextra -std=c11` y sin asignaciones dinamicas en rutas real-time.
  - Riesgo de regresion en pruebas existentes de `dj_console`, `audio_synthesizer` y `core/audio`; mitigado manteniendo compatibilidad de firmas publicas y verificando toda la suite afectada.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion y Pruebas TDD (Test-First)
- [x] Lectura completa de `AGENTS.md` y plantillas canonicas.
- [x] Redaccion de ADR `0241`, Caso de Uso `226`, Especificacion Tecnica `DOC_A2_US_4_8` y Plan `PLAN_A2_US_4_8`.
- [ ] Redaccion previa del archivo de pruebas `test/features/dj_console/a2_us_4_8_dj_effects_graph_test.dart` cubriendo todos los criterios de aceptacion.

### Paso 2: Capa Nativa C11 (`native/engine/`)
- [ ] Implementacion de `tunner_dj_fx.h` y `tunner_dj_fx.c` (Biquad DF2T, EQ Isolator LR4, Filtro Bipolar, Stereo Delay, Windowed-Sinc Resampler, WSOLA Time-Stretcher, Freeverb 8 combs + 4 all-pass, FFT Partitioned Convolver $O(N \log M)$, Bypass Crossfader).
- [ ] Integracion en `tunner_audio_engine.h` y `tunner_audio_engine.c` con comandos SPSC, `loop_enabled = 0` por defecto y cero `malloc`/`free` en `tunner_engine_render_block`.
- [ ] Actualizacion de `hook/build.dart` y `native/engine/CMakeLists.txt`.

### Paso 3: Capa de Dominio e Infraestructura Dart (`lib/core/audio/`, `lib/features/audio_synthesizer/`, `lib/features/dj_console/`)
- [ ] Actualizacion de `SchroederReverbEngine` (8 combs + 4 all-pass) e `IrConvolutionProcessor` (FFT particionada $O(N \log M)$).
- [ ] Ampliacion de `NativeAudioEngineFfi` con comandos de efectos DJ y funciones DSP nativas.
- [ ] Implementacion de `DjFaderLaw` (escala dB), estado biquad persistente por deck en `DjAudioProcessor`, y `loop: false` por defecto en `DjDeckAudioService` + `MemoryDjDeckAudioPlayer`.

### Paso 4: Capa de Presentacion y Conexion Real (`lib/features/dj_console/presentation/`)
- [ ] Conexion de `DjConsoleViewModel` hacia el grafo nativo (`IDjDeckAudioGraphFx` / `DjDeckAudioService`) para EQ, kills, filtro, delay, reverb, WSOLA key-lock, loop y fader en dB.
- [ ] Limpieza de etiquetas `(Solo grabacion)` en `DjVerticalChannelStrip` y `DjStudioWorkstationView`, mostrando valor en dB en los faders.

### Paso 5: Pruebas, Verificacion y Commit
- [ ] Compilacion C11 con `gcc` y `clang` (`-std=c11 -Wall -Wextra`).
- [ ] `dart format --output=none --set-exit-if-changed`.
- [ ] `flutter analyze --no-fatal-infos`.
- [ ] `flutter test test/features/dj_console/ test/features/audio_synthesizer/` (y pruebas relacionadas de `core/audio` y `mixer`).
- [ ] Commit limpio en rama `audit2/p4/us-4-8-efectos-y-dj-sobre-el-grafo` sin abrir PR.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `6bb7bdf` en la rama `audit2/p4/us-4-2-motor-de-audio-miniaudio-con-grafo`.
- **Mitigacion Inmediata:** Reversion atomica mediante `git reset --hard 6bb7bdf` en la rama `audit2/p4/us-4-8-efectos-y-dj-sobre-el-grafo` o deshabilitacion selectiva de los nodos FX mediante bypass nativo por pista/bus.

---

## 5. Criterios de Aceptacion (Definition of Done)

Para que este plan se considere completado:
- [ ] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md) y cero emojis.
- [ ] Cero asignaciones dinamicas (`malloc`/`free`) ni bloqueos en `tunner_engine_render_block`.
- [ ] Todas las pruebas en `a2_us_4_8_dj_effects_graph_test.dart`, `dj_console/` y `audio_synthesizer/` pasando al 100%.
- [ ] Compilacion C11 limpia en `gcc` y `clang`, `dart format` y `flutter analyze --no-fatal-infos` sin errores.
- [ ] Documentacion tecnica, plan, caso de uso y ADR 0241 completos.
