# Documentacion Tecnica: Retiro de audioplayers de las Rutas de Tiempo Real (A2-US-4.7)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-7`
- **Titulo Oficial:** `Enrutamiento Nativo Real-Time para Notas, Metronomo, Dron, SFX y Timeline sin audioplayers ni BytesSource`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el retiro de `audioplayers` y `BytesSource` de todas las rutas de reproduccion en tiempo real de **Tunner**, enrutando notas melodicas y SoundFont, clics de metronomo, diapason continuo, dron armonico en bucle, efectos SFX y reproduccion de timeline directamente hacia el grafo pull nativo C11 (`NativeAudioEngineFfi` y `NativeSequencerFfi` sobre `miniaudio`).

La sustitucion elimina la escritura de archivos WAV temporales con hash de 20 bits en disco, erradica la latencia de canales de plataforma y resuelve el colapso monofonico y las finalizaciones espurias causadas por compartir un unico `AudioPlayer` por canal. El enrutamiento queda controlado por el feature flag `useNativeAudioEngine` (habilitado por defecto en produccion cuando la libreria nativa esta disponible), preservando un fallback seguro a `MemoryAudioSynthesizerService` / `MemoryStudioAudioEngine` o al motor legacy cuando el flag es `false`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Antes de esta intervencion, `AudioSynthesizerService` delegaba todas las reproducciones en tiempo real sobre `StudioAudioEngine` y `StudioAudioChannel`, acoplados a `package:audioplayers` y `BytesSource`:
1. **Archivos temporales con hash de 20 bits:** `BytesSource` materializa bytes WAV en archivos temporales del sistema operativo en plataformas de escritorio/moviles, introduciendo E/S de disco en rutas criticas de baja latencia y riesgo de colisiones o acumulacion en `/tmp`.
2. **Colapso monofonico y completion espuria:** Un unico `AudioPlayer` en `_noteChannel` reemplazaba la nota anterior al disparar acordes o notas rapidas (`playNoteTone` / `playPcmWav`), anulando la polifonia y emitiendo eventos de parada prematuros.
3. **Desacople del grafo DSP nativo:** Los clics, notas, diapason, dron, SFX y timeline quedaban fuera del grafo en punto flotante (`tracks -> buses -> master` con limitador look-ahead) construido en `A2-US-4.2` y `A2-US-4.3`.

### 2.2 Fundamento Teorico / Fisico / Musical
1. **Sintesis Polifonica Armonica en Tiempo Real (`TUNNER_SOURCE_SYNTH_POLY`):**
   Cada una de las 32 voces independientes oscila con incremento de fase continuo:
   $$\Delta \phi = \frac{2\pi f_0}{f_s}, \quad x(n) = g \cdot E_{\text{ADSR}}(n) \cdot \left(0.72 \sin(\phi) + 0.20 \sin(2\phi) + 0.08 \sin(3\phi)\right)$$
   con ataque lineal de $3\text{ ms}$, decaimiento de $35\text{ ms}$ hacia nivel de sostenimiento $0.85$ y liberacion lineal de $25\text{ ms}$ para evitar discontinuidades de amplitud.
2. **Remuestreo por Interpolacion Lineal en Slots PCM (`TUNNER_SOURCE_PCM_CLIPS`, `DRONE_CLIP`, `TIMELINE_CLIP`):**
   Para buffers decodificados en RAM con frecuencia de muestreo origen $f_{\text{src}}$ (ej. $44100\text{ Hz}$) y motor operando a $f_s$ (ej. $48000\text{ Hz}$) a velocidad $r \in [0.5, 2.0]$:
   $$\Delta p = r \cdot \frac{f_{\text{src}}}{f_s}, \quad y(p) = (1 - \alpha) x[\lfloor p \rfloor] + \alpha x[\lfloor p \rfloor + 1], \quad \alpha = p - \lfloor p \rfloor$$
   aplicando rampas de entrada y salida de $2\text{ ms}$ en transiciones `start`/`stop` para garantizar ausencia total de clics digitales.
3. **Metronomo Woodblock Atonal Continuo:**
   `tunner_sequencer_trigger_click` reutiliza el banco polifonico de 4 voces woodblock de `TunnerSequencer` ($3800\text{ Hz}$ acento, $2800\text{ Hz}$ pulso secundario) dentro de `TUNNER_SOURCE_METRONOME`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Enrutamiento Nativo por Defecto):** Con `useNativeAudioEngine == true` y binario nativo disponible, `AudioSynthesizerService` y `StudioCompositionRoot` enrutan notas, metronomo, diapason, dron, SFX y timeline hacia `NativeAudioEngineFfi` y `NativeSequencerFfi`.
- **REQ-02 (Cero Archivos Temporales ni BytesSource):** Ninguna ruta en tiempo real bajo `useNativeAudioEngine == true` instancia `AudioPlayer`, invoca `BytesSource` ni crea archivos en el directorio temporal del sistema.
- **REQ-03 (Polifonia Simultanea Real):** `playNoteTone` y `playPcmWav` ejecutan multiples notas/clips simultaneamente en bancos de 32 voces y 32 slots PCM mezclados en punto flotante sin truncamiento ni completion espuria.
- **REQ-04 (Feature Flag y Fallback Seguro):** El parametro `useNativeAudioEngine` permite desactivar el enrutamiento nativo (`false`), cayendo de manera segura a `MemoryAudioSynthesizerService` / `MemoryStudioAudioEngine` (cuando `disablePlatformPlugin == true`) o al motor legacy `StudioAudioEngine` (`audioplayers`). Si el binario nativo no esta disponible en el entorno, el sistema degrada automaticamente al fallback seguro.
- **REQ-05 (Control Unificado de Transporte en Timeline y Dron):** `NativeStudioAudioEngine.stopAll()` detiene tanto canales como clips activos de timeline, dron y diapason con desvanecimiento suave de $2\text{ ms}$.

### 3.2 Casos de Borde y Condiciones de Error
- **Buffer WAV vacio o corrupto en `playPcmWav` / `startDroneLoop`:** `OfflineWavDecoder.decode` captura `FormatException` de forma controlada y registra advertencia sin cerrar o bloquear el motor nativo.
- **Saturacion de voces/slots:** Superadas las 32 voces simultaneas en `TUNNER_SOURCE_SYNTH_POLY`, se roba la voz en fase de liberacion o de menor amplitud restante; en el pool de clips se rechaza limpiamente o se espera liberacion en el hilo de control sin bloquear el callback de audio.
- **Entorno CI sin hardware de audio:** Si `tunner_engine_start_duplex` retorna codigo negativo, el motor nativo sigue operativo en memoria compartida y `renderBlock()` continua generando audio determinista.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa Nativa (`native/engine/`)
- `tunner_sequencer.h` / `tunner_sequencer.c`: Comando SPSC `TUNNER_SEQ_CMD_TRIGGER_CLICK` y funcion `tunner_sequencer_trigger_click`.
- `tunner_audio_engine.h` / `tunner_audio_engine.c`:
  - Tipos de fuente `TUNNER_SOURCE_SYNTH_POLY` (7), `TUNNER_SOURCE_PCM_CLIPS` (8), `TUNNER_SOURCE_DRONE_CLIP` (9), `TUNNER_SOURCE_TIMELINE_CLIP` (10).
  - Mapa canonico de pistas: Pista 0 (`SEQUENCER`), Pista 1 (`METRONOME`), Pista 2 (`SYNTH_POLY`), Pista 3 (`SINE` diapason), Pista 4 (`PCM_CLIPS` notas/SFX), Pista 5 (`DRONE_CLIP`), Pista 6 (`TIMELINE_CLIP`).
  - Gestion de memoria sin `malloc`/`free`/mutex dentro de `tunner_engine_render_block`: asignacion y recuperacion de buffers exclusivamente en el hilo de control sincronizada mediante atomicos C11 (`acquire`/`release`).

### 4.2 Capa de Infraestructura / Datos (`lib/features/audio_synthesizer/data/` y `lib/app/`)
- `native_audio_engine_ffi.dart` y `native_sequencer_ffi.dart`: Bindings FFI tipados con `@DefaultAsset` y carga segura `customLibraryPath`.
- `native_studio_audio_engine.dart`: Implementacion de `IStudioAudioEngine` e `IStudioAudioChannel` sobre `NativeAudioEngineFfi` y `OfflineWavDecoder`, respetando la invariante de que `setVolume` durante pausa nunca reanuda la reproduccion.
- `audio_synthesizer_service.dart`: Integracion del flag `useNativeAudioEngine`, asignacion de pistas nativas para notas, metronomo, diapason, dron, SFX y timeline, y fallback controlado a `IStudioAudioEngine` legacy/memoria.
- `studio_composition_root.dart`: Cableado unico con `useNativeAudioEngine` por defecto `true` en produccion.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** Bloque de audio de $128$ muestras ($2.67\text{ ms}$ a $48\text{ kHz}$), cero E/S de disco y cero serializacion por canal de plataforma en rutas de tiempo real.
- **Consumo de CPU:** Cero busy-waiting; mezcla lineal en C11 sobre arrays de `float` con interpolacion directa.
- **Consumo de Memoria:** Liberacion determinista en `dispose()` y recuperacion automatica de buffers de clips finalizados en cada invocacion de control.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/features/audio_synthesizer/a2_us_4_7_remove_audioplayers_realtime_test.dart`: Validacion integral de rutas nativas (notas, metronomo, dron, SFX, timeline), cero archivos temporales ni `BytesSource`, feature flag `useNativeAudioEngine` y polifonia simultanea.
- [ ] `flutter test test/features/audio_synthesizer/ test/features/tuner/ test/features/metronome/`.
- [ ] `flutter test test/core/architecture/` (limites de arquitectura limpia y grafo aciclico).
- [ ] `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *ADR 0237: Motor de Audio Nativo Real-Time sobre miniaudio con Grafo Pull.*
2. *ADR 0239: Secuenciador Sample-Accurate y Metronomo Integrados en el Grafo Nativo.*
3. *ADR 0242: Enrutamiento Nativo en Tiempo Real y Feature Flag useNativeAudioEngine.*
4. *Especificacion C11 (`<stdatomic.h>`) y Dart FFI Native Assets.*
