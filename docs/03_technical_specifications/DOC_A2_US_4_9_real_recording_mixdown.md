# Documentacion Tecnica: Grabacion Real Master, Toma del Usuario y Mixdown del Vault (A2-US-4.9)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-9`
- **Titulo Oficial:** `Captura Real del Bus Maestro via FFI, Integracion de Toma del Usuario y Mixdown Multitrack Real en Media Vault`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion tecnica define la implementacion de la historia `A2-US-4.9` (Issue `#349`) para eliminar capturas vacias, omisiones de toma de practica y fallbacks artificiales en tres subsistemas clave de **Tunner**: (1) captura real del bus maestro desde el grafo nativo `TunnerAudioEngine` hacia `StudioMasterCaptureService` y reactivacion del boton `REC MASTER` en la consola maestra; (2) lectura, decodificacion canonica WAV (`CanonicalWavCodec` / `OfflineWavDecoder`), remuestreo y mezcla real de la toma del usuario (`practice_recorder`) en la exportacion de stems y `master_mixdown.wav`; y (3) mejora integral del mixdown del `media_vault` con remuestreo sinc/lineal por pista, recorte temporal (`trimStartMs` / `trimEndMs`), renderizado MIDI SMF con instrumentos reales (`OfflineScoreWavRenderer` / SoundFont) y limitador maestro de fase cero (`OfflineMasterLimiter`).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. **Bus Maestro sin captura real desde el grafo nativo:** `TunnerAudioEngine` solo mantenia un anillo de entrada de microfono (`capture_ring`), pero no un tap de salida del bus maestro post-limitador. `StudioMasterCaptureService` generaba archivos WAV vacios si no recibia llamadas manuales a `appendStereoSamples`. Ademas, en `A2-US-2.4` el boton `REC MASTER` fue deshabilitado como marcador `REC MASTER (FASE 4)`.
2. **Toma del usuario desconectada y sin remuestreo:** `ScoreEditorController.exportStemsAndMidi` nunca leia el WAV grabado en disco de `activeRecording`, y `StemAudioSynthesizer.exportStemsAndMidi` anteponia una cabecera WAV cruda sin decodificar, sin remuestrear al `sampleRate` destino y sin sumar la toma al `master_mixdown.wav`.
3. **Mixdown limitado del `media_vault`:** `TimelineMixdownIsolateHelper` mezclaba `Float64List` ignorando el `sampleRate` por activo, `TimelineClipEntity` no soportaba `trimStart` / `trimEnd`, los clips MIDI sin `pcmSamples` producian un clic de 440 Hz en lugar de musica instrumental y el bus final usaba recorte duro (`hardClipLimit`).

### 2.2 Fundamento Teorico / Fisico / Musical
1. **Remuestreo por Kernel Sinc Enventanado (Windowed Sinc Interpolation):**
   Para convertir una senal discreta $x[n]$ a frecuencia de muestreo $f_{s,\text{in}}$ hacia $f_{s,\text{out}}$ (razon $r = f_{s,\text{in}} / f_{s,\text{out}}$), cada muestra de salida en posicion fraccionaria $t_m = m \cdot r$ se reconstruye mediante convolucion discreta con un filtro paso-bajo ideal truncado por ventana de Hann de semiancho $K = 8$ ($2K = 16$ taps):
   $$h(u) = \text{sinc}\left(f_c \cdot u\right) \cdot w_{\text{Hann}}\left(\frac{u}{K}\right), \quad f_c = \min\left(1.0, \frac{f_{s,\text{out}}}{f_{s,\text{in}}}\right)$$
   $$\text{sinc}(z) = \frac{\sin(\pi z)}{\pi z}, \quad w_{\text{Hann}}(\tau) = 0.5\left(1 + \cos(\pi \tau)\right) \text{ para } |\tau| < 1$$
   El escalado $f_c$ atenua frecuencias por encima del nuevo limite de Nyquist $f_{s,\text{out}}/2$ durante submuestreo, evitando aliasing. Los pesos se normalizan por $\sum h(u)$ para preservar ganancia unitaria DC exacta.
2. **Limitador Maestro Look-Ahead Offline de Fase Cero (`OfflineMasterLimiter`):**
   Dado un buffer ya materializado en memoria, la ventana look-ahead inspecciona el pico futuro en $[i, i + L)$ con $L = \text{round}(0.005 \cdot f_s)$ (5 ms), calculando la ganancia objetivo $g_{\text{target}}[i] = \min(1.0, C / \max_{k \in [i, i+L)} |x[k]|)$ para techo $C = 0.998$ ($\approx -0.017\text{ dBFS}$). La envolvente de ganancia suaviza el ataque ($\tau_a = 1.5\text{ ms}$) y la relajacion ($\tau_r = 50.0\text{ ms}$), acotando $g[i] \le C / |x[i]|$ para garantizar $|y[i]| \le C$ sin introducir retardo temporal ni desplazamiento de fase en los clips del timeline.
3. **Anillo SPSC Lock-Free para Tap Maestro en C11:**
   La capacidad estatica `TUNNER_ENGINE_MASTER_RING_FRAMES = 65536` ($\approx 1.36\text{ s}$ a 48 kHz) en potencia de dos permite indexacion por mascara de bits y memoria atomica `acquire`/`release` sin `malloc` ni `pthread_mutex_lock` dentro de `_tunner_process_chunk`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (REC Master Real):** `StudioMasterCaptureService` soporta conexion via `IMasterBusAudioTap` hacia `NativeAudioEngineFfi`, habilitando la captura en el bus maestro del grafo nativo, drenando bloques no vacios mediante temporizador no bloqueante (`Timer.periodic` de 20 ms) y vaciado sincrono final al detener, generando un archivo WAV valido conforme a `OfflineWavDecoder.validateStrict`.
- **REQ-02 (Reactivacion de REC MASTER en UI):** `MasterStripPanel` habilita el boton `master_rec_btn` con texto veraz (`REC MASTER` / `GRABANDO`) conectado a `startMasterRecording` / `stopMasterRecording`, manteniendo consistencia con `A2-US-2.4` para los controles aun sin motor en vivo en esta rama.
- **REQ-03 (Toma del Usuario en Exportacion y Mixdown):** `PracticeRecorderController`, `ScoreEditorController` y `StemAudioSynthesizer` leen la toma del usuario desde disco/bytes, la decodifican mediante `CanonicalWavCodec` / `OfflineWavDecoder`, la remuestrean al `sampleRate` destino y la mezclan tanto en `master_mixdown.wav` como en su stem dedicado `user_recorded_take.wav`.
- **REQ-04 (Mixdown del Media Vault):** `TimelineClipEntity` incorpora `trimStartMs` y `trimEndMs`; `TimelineMixdownIsolateHelper` aplica remuestreo sinc o lineal por pista, recorte temporal por clip, renderizado de secuencias MIDI SMF con instrumentos reales (respetando GM Program `0xC0`, Bank Select, percusion en canal 9 banco 128 y tempo) y limitacion maestra `OfflineMasterLimiter`.

### 3.2 Casos de Borde y Condiciones de Error
- **Buffer nativo sin hardware de audio (headless/CI):** `tunner_engine_render_block` y `renderBlockPlanar` alimentan el anillo `master_capture_ring` de forma identica al callback duplex `miniaudio`, permitiendo verificacion determinista sin placa de sonido fisica.
- **Toma del usuario inexistente o vacia:** Si el archivo no existe o su longitud es nula, la exportacion de partitura y stems continua sin fallo y omite la toma con advertencia en el logger.
- **Recorte invertido o fuera de rango (`trimEndMs <= trimStartMs` o mayor que la duracion del activo):** Se sanea mediante acotamiento determinista `[0, sourceSamples.length]`, produciendo silencio limpio de longitud cero sin excepciones de indice.
- **Clip MIDI sin banco SoundFont externo:** Se renderiza con `SoundFontSynthesizerService` (banco `TunnerAcousticSoundFontBank` / `TimGM6mb.sf2` si esta disponible) o `OfflineScoreWavRenderer` con sintesis polifonica real.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/core/audio/domain/`, `lib/features/*/domain/`)
- `lib/core/audio/domain/i_master_bus_audio_tap.dart`: Puerto puro `IMasterBusAudioTap` para desacoplar `core` de `NativeAudioEngineFfi`.
- `lib/core/audio/domain/audio_resampler.dart`: `AudioResampler` y `ResampleQuality` (`windowedSinc`, `linear`) para mono y estereo planar.
- `lib/core/audio/domain/offline_master_limiter.dart`: `OfflineMasterLimiter` de fase cero para buffers mono y estereo.
- `lib/features/audio_synthesizer/domain/midi_smf_renderer.dart`: Extractor de eventos SMF (`OfflineNoteEvent` con GM program, banco 0/128, pan CC10, velocity y tempo) y puente de renderizado hacia `OfflineScoreWavRenderer`.
- `lib/features/audio_synthesizer/domain/stem_audio_synthesizer.dart`: Decodificacion canonica, remuestreo y mezcla de `recordedTake` en `exportStemsAndMidi` y `exportFullSongStemsAndMidi`.
- `lib/features/media_vault/domain/timeline_project_entity.dart`: Campos `trimStartMs`, `trimEndMs`, getters `trimStart` / `trimEnd` y metodo `trimClip`.

### 4.2 Capa de Infraestructura / Datos (`native/engine/`, `lib/core/audio/infrastructure/`, `lib/features/*/data/`)
- `native/engine/tunner_audio_engine.h` y `tunner_audio_engine.c`: Anillo SPSC `master_capture_ring` de 65536 frames, bandera atomica `master_capture_enabled`, y funciones exportadas `tunner_engine_set_master_capture_enabled` / `tunner_engine_read_master_pcm`.
- `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`: Implementacion de `IMasterBusAudioTap` y enlaces FFI nativos.
- `lib/core/audio/infrastructure/studio_master_capture_service.dart`: Soporte para `IMasterBusAudioTap` (`attachMasterBusTap`, drenaje periodico no bloqueante, `drainMasterBusTap`, `capturedFrameCount`).
- `lib/features/media_vault/data/timeline_mixdown_isolate_helper.dart`: Recopilacion de `sampleRate` y `rawBytes` MIDI/score por activo, remuestreo por pista, recorte `trimStartMs`/`trimEndMs`, render MIDI real y limitador maestro.
- `lib/features/practice_recorder/data/practice_recorder_service.dart`: Metodo `readRecordedWavBytes(String filePath)` para lectura segura de tomas WAV en disco.

### 4.3 Capa de Presentacion (`lib/core/audio/presentation/`, `lib/features/*/presentation/`)
- `lib/core/audio/presentation/panels/master_strip_panel.dart`: Reactivacion del boton `master_rec_btn` (`REC MASTER` / `GRABANDO`).
- `lib/features/practice_recorder/presentation/practice_recorder_controller.dart`, `lib/features/score_editor/presentation/score_editor_controller.dart`, `lib/features/tuner/presentation/tuner_viewmodel.dart`: Lectura asincrona de bytes WAV de la toma activa via gateway/controlador hacia la exportacion.
- `lib/features/media_vault/presentation/media_vault_viewmodel.dart` y `lib/features/media_vault/domain/media_vault_headless_controller.dart`: Exposicion de `trimClip` y propagacion del sintetizador SoundFont al mixdown cuando esta disponible.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Cero asignaciones en el callback de audio C11:** El tap del bus maestro opera exclusivamente sobre el anillo estatico `master_capture_ring` con operaciones atomicas lock-free.
- **Sin busy-waiting en Dart:** El drenaje periodico en `StudioMasterCaptureService` utiliza `Timer.periodic(Duration(milliseconds: 20))` con buffers reutilizables preasignados (`Float32List`), cancelado inmediatamente al detener o liberar el servicio.
- **Mixdown fuera del hilo UI:** `TimelineMixdownIsolateHelper.renderWavMixdownAsync` ejecuta remuestreo, sintesis MIDI y limitacion dentro de `Isolate.run`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/features/practice_recorder/a2_us_4_9_real_recording_and_mixdown_test.dart`
- [ ] `test/features/mixer/a2_us_2_4_truthful_labels_and_hidden_controls_test.dart`
- [ ] `test/core/audio/studio_master_hardware_console_widget_test.dart`
- [ ] `dart format --output=none --set-exit-if-changed`
- [ ] `flutter analyze --no-fatal-infos`
- [ ] `flutter test test/features/practice_recorder/ test/features/media_vault/ test/features/audio_synthesizer/`

---

## 7. Referencias Tecnicas y Bibliografia

1. *Smith, J. O. (2015). "Digital Audio Resampling Home Page" (Bandlimited Sinc Interpolation), CCRMA, Stanford University.*
2. *Giannoulis, D., Massberg, M., & Reiss, J. D. (2012). "Digital Dynamic Range Compressor Design", JAES.*
3. *Standard MIDI-File Format Spec. 1.1, MIDI Manufacturers Association (MMA).*
4. *Multimedia Programming Interface and Data Specifications 1.0 (RIFF/WAVE), Microsoft & IBM.*
