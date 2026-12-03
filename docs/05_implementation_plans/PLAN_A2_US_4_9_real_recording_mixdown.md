# Plan de Implementacion: Grabacion Real Master, Toma del Usuario y Mixdown del Vault (A2-US-4.9)

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-A2-US-4-9`
- **Titulo de la Implementacion:** `Grabacion Real del Bus Maestro (FFI), Toma del Usuario Remuestreada en Stems/Mixdown y Mixdown Completo del Media Vault`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR 0243: Grabacion Real del Bus Maestro, Toma del Usuario y Mixdown del Vault](../04_adrs/0243_real_master_recording_user_take_and_vault_mixdown.md)
- **Documento Funcional Base:**
  - [Especificacion Tecnica: Grabacion Real Master, Toma del Usuario y Mixdown del Vault](../03_technical_specifications/DOC_A2_US_4_9_real_recording_mixdown.md)
  - [UC-228: Grabacion Real del Bus Maestro, Toma del Usuario y Mixdown del Vault](../02_use_cases/228_uc_real_recording_and_vault_mixdown.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Completar el pipeline real de grabacion y mezcla offline/en vivo de **Tunner** (`A2-US-4.9`, Historia `#349`):
1. Captura real del bus maestro en `StudioMasterCaptureService` conectada al motor nativo `NativeAudioEngineFfi` sin buffers vacios y reactivacion del boton `REC MASTER` ocultado en `A2-US-2.4`.
2. Decodificacion canonica (`CanonicalWavCodec` / `OfflineWavDecoder`), remuestreo al `sampleRate` destino e integracion real de la toma del usuario (`practice_recorder`) en `exportStemsAndMidi` y `exportFullSongStemsAndMidi` (tanto en stem como en `master_mixdown.wav`).
3. Evolucion del mixdown de `media_vault` (`TimelineMixdownIsolateHelper`) con remuestreo sinc/lineal por pista, recorte temporal por clip (`trimStartMs` / `trimEndMs`), renderizado MIDI SMF con instrumentos reales (`OfflineScoreWavRenderer` / SoundFont) y limitador maestro de fase cero (`OfflineMasterLimiter`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Tap de captura maestra en `native/engine/tunner_audio_engine.h/.c` y `NativeAudioEngineFfi`, interfaz `IMasterBusAudioTap` en `lib/core/audio/domain/` y drenaje en `StudioMasterCaptureService`.
  - Utilidades puras `AudioResampler` (`windowedSinc` y `linear`) y `OfflineMasterLimiter` en `lib/core/audio/domain/`.
  - Reactivacion de `REC MASTER` en `MasterStripPanel` y alineacion de `a2_us_2_4_truthful_labels_and_hidden_controls_test.dart` y `studio_master_hardware_console_widget_test.dart`.
  - Lectura de toma WAV en `PracticeRecorderController` / `PracticeRecorderService`, propagacion desde `ScoreEditorController` / `TunerViewModel` y mezcla/remuestreo en `StemAudioSynthesizer`.
  - `trimStartMs` / `trimEndMs` en `TimelineClipEntity`, `trimClip` en controladores/ViewModel de `media_vault`, renderizador MIDI SMF `MidiSmfRenderer` y actualizacion de `TimelineMixdownIsolateHelper` + `UniversalMediaIoService`.
- **Excluido (Out-of-Scope):**
  - Activacion de EQ parametrico maestro, compresor maestro o cadena FX DJ en el grafo tiempo real (cubiertos en `A2-US-4.8` y otras historias de Fase 4).
  - Exportacion a formatos comprimidos con perdida dependientes de procesos externos.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (analisis estricto habilitado en `analysis_options.yaml`).
  - Flutter SDK: Canal estable con Native Assets (`hook/build.dart` compilando `tunner_audio_engine` en C11).
  - Motor nativo existente: `libtunner_audio_engine` (`miniaudio.h` + `TinySoundFont` `tsf.h`).
- **Riesgo Tecnologico:**
  - **Introduce dependencias nativas o FFI?** Extiende `tunner_audio_engine.c/.h` con dos simbolos SPSC lock-free sin nuevas bibliotecas externas ni asignaciones dinamicas en el callback.
  - **Afecta el rendimiento del bucle principal de Flutter?** No; el drenaje de captura maestra usa buffers reutilizables cada 20 ms y el mixdown del vault se ejecuta en `Isolate.run`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (`lib/core/audio/domain/`, `lib/features/*/domain/`)
- [ ] Crear `IMasterBusAudioTap` en `lib/core/audio/domain/i_master_bus_audio_tap.dart`.
- [ ] Crear `AudioResampler` (`windowedSinc` 16 taps + `linear`) en `lib/core/audio/domain/audio_resampler.dart` con derivacion matematica documentada.
- [ ] Crear `OfflineMasterLimiter` en `lib/core/audio/domain/offline_master_limiter.dart` con constantes DSP documentadas.
- [ ] Crear `MidiSmfRenderer` en `lib/features/audio_synthesizer/domain/midi_smf_renderer.dart` para extraer y renderizar eventos MIDI SMF (GM Program, banco 0/128, pan, velocity y tempo) mediante `OfflineScoreWavRenderer`.
- [ ] Actualizar `StemAudioSynthesizer` para decodificar la toma del usuario con `CanonicalWavCodec`/`OfflineWavDecoder`, remuestrear con `AudioResampler` e incluirla en `master_mixdown.wav` y stem dedicado.
- [ ] Extender `TimelineClipEntity` / `TimelineProjectEntity` / `MediaVaultHeadlessController` con `trimStartMs`, `trimEndMs` y `trimClip`.

### Paso 2: Capa de Infraestructura / Datos y Motor Nativo
- [ ] Anadir `master_capture_ring` SPSC lock-free, `tunner_engine_set_master_capture_enabled` y `tunner_engine_read_master_pcm` en `native/engine/tunner_audio_engine.h/.c`.
- [ ] Implementar `IMasterBusAudioTap` en `NativeAudioEngineFfi`.
- [ ] Integrar `IMasterBusAudioTap` en `StudioMasterCaptureService` (drenaje periodico + drenaje sincrono al detener, `capturedFrameCount`).
- [ ] Actualizar `PracticeRecorderService` con lectura segura de WAV en disco (`readRecordedWavBytes`).
- [ ] Actualizar `TimelineMixdownIsolateHelper` y `UniversalMediaIoService` para usar remuestreo por pista, recorte `trimStartMs`/`trimEndMs`, render MIDI real y `OfflineMasterLimiter`.

### Paso 3: Capa de Presentacion y Pruebas
- [ ] Reactivar `REC MASTER` en `MasterStripPanel` conectado a `startMasterRecording` / `stopMasterRecording`.
- [ ] Conectar lectura de `activeRecording` desde `PracticeRecorderController` -> `TunerViewModel` -> `ScoreEditorController.exportStemsAndMidi`.
- [ ] Exponer `trimClip` en `MediaVaultViewModel`.
- [ ] Escribir primero `test/features/practice_recorder/a2_us_4_9_real_recording_and_mixdown_test.dart`.
- [ ] Actualizar `test/features/mixer/a2_us_2_4_truthful_labels_and_hidden_controls_test.dart` y `test/core/audio/studio_master_hardware_console_widget_test.dart` para reflejar la reactivacion de `REC MASTER`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test test/features/practice_recorder/ test/features/media_vault/ test/features/audio_synthesizer/` y pruebas afectadas (`test/core/audio/`, `test/features/mixer/`, `test/core/architecture/`).

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `7927ca99` en la rama `audit2/p4/us-4-6-render-offline-unificado-con-stems-por`.
- **Mitigacion Inmediata:**
  - Todas las nuevas propiedades (`trimStartMs`, `trimEndMs`, `masterBusTap`, `recordedTakeWavBytes`, `resampleQuality`) poseen valores por defecto retrocompatibles para no alterar firmas existentes.
  - Si surge una regresion, puede revertirse la rama `audit2/p4/us-4-9-grabacion-real-master-toma-del-usuario` sin impactar `us-4-6`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a [AGENTS.md](../../AGENTS.md) (cero emojis, constantes DSP documentadas, Pure Dart en dominio, sin `core -> features`).
- [ ] `REC MASTER` captura audio real del bus maestro sin buffers vacios y esta reactivado en UI.
- [ ] Toma del usuario decodificada via `CanonicalWavCodec`/`OfflineWavDecoder`, remuestreada e incluida en export/mixdown.
- [ ] Mixdown del `media_vault` con remuestreo sinc/lineal por pista, recorte `trimStart`/`trimEnd`, MIDI con instrumentos reales y limitador maestro.
- [ ] `dart format`, `flutter analyze --no-fatal-infos` y suites de pruebas pasando al 100%.
