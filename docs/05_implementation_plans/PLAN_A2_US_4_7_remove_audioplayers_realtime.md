# Plan de Implementacion: Retirar audioplayers de las Rutas de Tiempo Real (A2-US-4.7)

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-04-7`
- **Titulo de la Implementacion:** `Enrutamiento Nativo Real-Time para Notas, Metronomo, Dron, SFX y Timeline con Feature Flag useNativeAudioEngine`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `docs/04_adrs/0242_native_realtime_routing_and_feature_flag.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_4_7_remove_audioplayers_realtime.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Retirar `audioplayers` y `BytesSource` (junto con la creacion de archivos temporales con hash de 20 bits en el directorio temporal del sistema) de todas las rutas de reproduccion en tiempo real de Tunner: notas sintetizadas/SoundFont, clics de metronomo, diapasón y dron armonico continuo, efectos SFX y reproduccion en vivo de timeline. Todas estas rutas deben enrutarse nativamente hacia `NativeAudioEngineFfi` y `NativeSequencerFfi` cuando el feature flag `useNativeAudioEngine` es `true` (valor por defecto en produccion cuando el binario nativo esta disponible), garantizando polifonia real sin colapso monofonico ni eventos `completion` espurios.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Documentacion previa obligatoria: Plan, Especificacion Tecnica (`DOC_A2_US_4_7`), ADR `0242` y Caso de Uso `227`.
  - Pruebas TDD previas en `test/features/audio_synthesizer/a2_us_4_7_remove_audioplayers_realtime_test.dart`.
  - Extensiones en `native/engine/tunner_audio_engine.h/.c` y `native/engine/tunner_sequencer.h/.c` para:
    - Banco polifonico de 32 voces sintetizadas por frecuencia arbitraria (`TUNNER_SOURCE_SYNTH_POLY`) para `playNoteTone`.
    - Disparo inmediato de clics woodblock sobre `TunnerSequencer` (`tunner_sequencer_trigger_click`) sin requerir transporte activo.
    - Pool de 32 slots PCM lock-free en el hilo de audio (`TUNNER_SOURCE_PCM_CLIPS`, `TUNNER_SOURCE_DRONE_CLIP`, `TUNNER_SOURCE_TIMELINE_CLIP`) con interpolacion lineal multi-sample-rate y bucle continuo sin clics para `playPcmWav`, `startDroneLoop` y reproduccion de timeline/canales.
  - Enlaces FFI en `NativeAudioEngineFfi` y `NativeSequencerFfi`.
  - Implementacion de `NativeStudioAudioEngine` / `NativeStudioAudioChannel` (implementando `IStudioAudioEngine` / `IStudioAudioChannel` sin `audioplayers` ni `BytesSource`).
  - Integracion en `AudioSynthesizerService` y `StudioCompositionRoot` con el feature flag `useNativeAudioEngine` (por defecto `true` en produccion si el motor nativo esta disponible) y fallback seguro a `MemoryAudioSynthesizerService` / `MemoryStudioAudioEngine` o `audioplayers` legacy solo cuando `useNativeAudioEngine` es `false` o en tests headless.
- **Excluido (Out-of-Scope):**
  - Refactorizacion de la cadena de efectos DJ (`EQ`, `Filter`, `Delay`, `Pitch/Tempo` sobre decks A/B) cubierta por `A2-US-4.8`.
  - Eliminacion total de la dependencia `audioplayers` de `pubspec.yaml` mientras permanezca el fallback legacy opt-out y la reproduccion de archivos comprimidos no PCM en `AudioPlaybackService`.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5` (`dart:ffi`, `package:ffi: ^2.1.3`).
  - Flutter SDK: `3.41.9` (`stable`).
  - Motor nativo: C11 (`-std=c11 -Wall -Wextra`, `<stdatomic.h>`) compilado por `hook/build.dart` sobre `miniaudio.h` v0.11.21.
  - Decodificador PCM en memoria: `OfflineWavDecoder` (Pure Dart, `lib/core/audio/domain/offline_wav_decoder.dart`).
- **Riesgo Tecnologico:**
  - **Concurrencia en memoria de clips PCM:** Los buffers de `playPcmWav`, `startDroneLoop` y timeline pueden superar `8192` tramas. Mitigacion: los buffers `float*` se asignan y liberan exclusivamente en el hilo de control (Dart/caller); el hilo de audio solo lee punteros publicados con `atomic_store(..., memory_order_release)` y transiciona el estado a `FINISHED` al concluir o desvanecerse (`2 ms`), sin ejecutar `malloc`/`free`/mutex en `tunner_engine_render_block`.
  - **Violacion de limites arquitectonicos (`ARCH-01`, `ARCH-07`):** `lib/core/audio/` no puede importar `lib/features/audio_synthesizer/`. Mitigacion: `NativeStudioAudioEngine` reside en `lib/features/audio_synthesizer/data/` implementando el contrato `IStudioAudioEngine` de `lib/core/audio/domain/`, y se inyecta desde `StudioCompositionRoot`.
  - **Compatibilidad con tests headless:** En entornos sin dispositivo de hardware o con `disablePlatformPlugins: true` / `MemoryStudioAudioEngine` inyectado, se preserva el comportamiento determinista sin errores de plugin.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Previa y Prueba TDD Base
- [ ] Lectura completa de `AGENTS.md`, `plantilla_documentacion.md` y `plantilla_plan_implementacion.md`.
- [ ] Crear `PLAN_A2_US_4_7_remove_audioplayers_realtime.md`, `DOC_A2_US_4_7_remove_audioplayers_realtime.md`, `0242_native_realtime_routing_and_feature_flag.md` y `227_uc_native_realtime_routing.md`.
- [ ] Escribir el test TDD `test/features/audio_synthesizer/a2_us_4_7_remove_audioplayers_realtime_test.dart` cubriendo: enrutamiento nativo para notas, metronomo, dron, SFX y timeline; cero archivos temporales ni `BytesSource`; feature flag `useNativeAudioEngine` y fallbacks; y polifonia simultanea real.

### Paso 2: Capa Nativa C11 (`native/engine/`)
- [ ] Agregar `TUNNER_SEQ_CMD_TRIGGER_CLICK` y `tunner_sequencer_trigger_click` en `tunner_sequencer.h/.c`.
- [ ] Agregar `TUNNER_SOURCE_SYNTH_POLY`, `TUNNER_SOURCE_PCM_CLIPS`, `TUNNER_SOURCE_DRONE_CLIP`, `TUNNER_SOURCE_TIMELINE_CLIP`, banco de 32 voces sintetizadas y pool de 32 slots PCM con interpolacion lineal y fade-out de 2 ms en `tunner_audio_engine.h/.c`.
- [ ] Verificar cero `malloc`/`calloc`/`realloc`/`free`/mutex dentro de `tunner_engine_render_block` y compilacion C11 limpia.

### Paso 3: Capa FFI y Adaptadores de Infraestructura en Dart
- [ ] Exponer las nuevas funciones nativas en `NativeAudioEngineFfi` y `NativeSequencerFfi`.
- [ ] Implementar `NativeStudioAudioEngine` y `NativeStudioAudioChannel` en `lib/features/audio_synthesizer/data/native_studio_audio_engine.dart`.
- [ ] Refactorizar `AudioSynthesizerService` para enrutar notas, metronomo, diapason, dron, SFX y timeline hacia `NativeAudioEngineFfi` / `NativeSequencerFfi` cuando `useNativeAudioEngine` es `true`, con fallback seguro cuando es `false` o no hay binario nativo.
- [ ] Actualizar `StudioCompositionRoot` (y verificar `TunerViewModel`, `MediaVaultViewModel`, `DjConsoleViewModel`) para propagar `useNativeAudioEngine` (default `true` en produccion).

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test test/features/audio_synthesizer/ test/features/tuner/ test/features/metronome/` y `test/core/architecture/`.
- [ ] Realizar commit limpio en `audit2/p4/us-4-7-retirar-audioplayers-de-las-rutas-de` sin abrir PR.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit `c09f86b` en `audit2/p4/us-4-3-secuenciador-sample-accurate-y-metronomo-dentro`.
- **Mitigacion Inmediata:** Establecer `useNativeAudioEngine: false` en `StudioCompositionRoot.create` o `AudioSynthesizerService` para reactivar el camino legacy de `StudioAudioEngine` (`audioplayers`) sin modificar contratos de dominio ni ViewModels.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Documentacion tecnica, plan, ADR `0242` y caso de uso `227` redactados sin emojis.
- [ ] Cero invocaciones a `audioplayers` o `BytesSource` y cero archivos temporales creados en rutas de tiempo real cuando `useNativeAudioEngine` es `true`.
- [ ] Notas simultaneas reproducidas polifonicamente sin colapso monofonico ni completion espuria.
- [ ] `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-fatal-infos` y suites `audio_synthesizer`, `tuner` y `metronome` pasando al 100%.
