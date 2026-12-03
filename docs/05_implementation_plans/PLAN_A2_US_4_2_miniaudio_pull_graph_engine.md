# Plan de Implementacion: Motor de Audio Nativo miniaudio con Grafo Pull, Buses y Limitador Master (A2-US-4.2)

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-04-2`
- **Titulo de la Implementacion:** `Motor de Audio Real-Time C11 sobre miniaudio con Grafo Pull, Buses, Cola SPSC y Limitador Look-Ahead`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0237_native_miniaudio_pull_graph_engine.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_4_2_miniaudio_pull_graph_engine.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar en `native/engine/` un motor de audio nativo en C11 full-duplex basado en `miniaudio.h` (decision arquitectonica D-1 de la auditoria forense v2), estructurado como un grafo pull determinista (`fuentes -> pistas -> buses -> master`), con ganancia en dB suavizada por muestra, paneo de potencia constante, envios auxiliares (sends), mute/solo, limitador look-ahead exclusivo en master sobre buses en punto flotante, cola de comandos SPSC lock-free Dart-a-C (`<stdatomic.h>`), medidores en memoria compartida sin asignaciones dinamicas en el callback de audio, compilacion via Native Assets (`hook/build.dart`) y enlace Dart FFI en `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Especificacion tecnica (`DOC_A2_US_4_2`), ADR (`0237`), caso de uso (`222_uc_miniaudio_pull_graph_engine.md`) y este plan.
  - Pruebas unitarias y de integracion FFI escritas antes de la implementacion (`test/features/audio_synthesizer/a2_us_4_2_miniaudio_engine_test.dart`).
  - Biblioteca nativa `native/engine/tunner_audio_engine.h`, `native/engine/tunner_audio_engine.c`, `native/engine/CMakeLists.txt` e inclusion de `native/engine/third_party/miniaudio.h` (v0.11.21).
  - Funcion pura determinista `tunner_engine_render_block(...)` reutilizada por el callback `miniaudio` y por pruebas en entornos Linux CI headless sin hardware de audio.
  - Actualizacion de `hook/build.dart` para compilar `tunner_audio_engine` junto a `tunner_dsp` sin alterar `tunner_dsp`.
  - Wrapper Dart FFI `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`.
- **Excluido (Out-of-Scope):**
  - Secuenciador sample-accurate de partitura y metrónomo integrado (historia P4.2).
  - Integracion de TinySoundFont y migracion completa del banco procedural (historia P4.3).
  - Retiro de `audioplayers` en pantallas de presentacion (historia P4.4).
  - Reemplazo de efectos DSP de DJ o convolucion FFT (historia P4.5).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5` con `dart:ffi` y `package:ffi: ^2.1.3`.
  - Flutter SDK: `3.41.9` (canal `stable`).
  - Native Assets: `hooks: ^2.0.2`, `code_assets: ^1.2.1`, `native_toolchain_c: ^0.19.2`.
  - Motor de E/S nativo: `miniaudio.h` v0.11.21 (MIT-0 / Public Domain), single-header C.
  - Estandar de compilacion C: C11 (`<stdatomic.h>`) para primitivas lock-free portables sin mutex en el callback.
- **Riesgo Tecnologico:**
  - Introduce compilacion nativa adicional en `hook/build.dart` (`tunner_audio_engine`).
  - Mitigacion en CI Linux headless: `miniaudio` usa enlace en tiempo de ejecucion (`dlopen`) en Linux/Android/Windows y `MA_NO_RUNTIME_LINKING` en Apple; ademas, `tunner_engine_render_block` permite verificar el grafo completo sin abrir dispositivo fisico ALSA/PulseAudio.
  - Mitigacion de hilo principal Flutter: comunicacion Dart-a-C via cola SPSC sin bloqueos y lectura C-a-Dart desde memoria compartida preasignada.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Previa y Prueba TDD Base
- [x] Lectura de `AGENTS.md` y plantillas maestras.
- [x] Redactar `PLAN_A2_US_4_2_miniaudio_pull_graph_engine.md`, `DOC_A2_US_4_2_miniaudio_pull_graph_engine.md`, `0237_native_miniaudio_pull_graph_engine.md` y `222_uc_miniaudio_pull_graph_engine.md`.
- [x] Escribir el test fallido inicial en `test/features/audio_synthesizer/a2_us_4_2_miniaudio_engine_test.dart` cubriendo grafo pull, rampas sin zipper noise, paneo constante, sends/mute/solo, limitador look-ahead solo en master, cola SPSC y medidores compartidos.

### Paso 2: Capa Nativa C11 (`native/engine/`)
- [x] Definir API publica en `native/engine/tunner_audio_engine.h` con estructuras ABI estables para comandos SPSC y medidores compartidos.
- [x] Implementar `native/engine/tunner_audio_engine.c` con grafo `fuentes -> pistas -> buses -> master`, conversion dB a lineal, rampas por muestra, paneo de potencia constante, buses en `float`, limitador look-ahead exclusivo en master, cola SPSC con `<stdatomic.h>`, cero `malloc`/`free` en el callback e integracion full-duplex con `miniaudio.h`.
- [x] Agregar `native/engine/CMakeLists.txt` y validar compilacion limpia con `gcc`/`clang` (`-Wall -Wextra -std=c11`).

### Paso 3: Build Hook y Wrapper Dart FFI (`hook/build.dart` y `lib/features/audio_synthesizer/data/`)
- [x] Actualizar `hook/build.dart` para compilar `tunner_audio_engine` en las 5 plataformas manteniendo `tunner_dsp` intacta.
- [x] Implementar `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart` siguiendo las reglas de seguridad FFI (A2-US-0.8) y Native Assets, con `dispose()` determinista y respaldo `Finalizer`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Ejecutar `flutter test test/features/audio_synthesizer/a2_us_4_2_miniaudio_engine_test.dart` y verificar 100% en verde.
- [x] Ejecutar `flutter analyze --no-fatal-infos`, `dart format --output=none --set-exit-if-changed`, tests de arquitectura (`test/core/architecture/`) y suite de `audio_synthesizer`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `1cb1134` en `origin/qa`.
- **Mitigacion Inmediata:** Reversion de los archivos nuevos en `native/engine/`, `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart` y restauracion de `hook/build.dart` para conservar unicamente `tunner_dsp`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md), sin emojis.
- [ ] Cero `malloc`/`free`/mutex en el callback de audio y en `tunner_engine_render_block`.
- [ ] Pruebas de `a2_us_4_2_miniaudio_engine_test.dart` y `flutter analyze` pasando al 100%.
- [ ] Documentacion tecnica, plan, caso de uso y ADR 0237 redactados.
