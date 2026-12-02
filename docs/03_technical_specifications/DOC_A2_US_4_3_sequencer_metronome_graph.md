# Documentacion Tecnica: Secuenciador Sample-Accurate y Metronomo dentro del Grafo de Audio (A2-US-4.3)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-3`
- **Titulo Oficial:** `Secuenciador Sample-Accurate de Partituras y Metronomo Integrados en el Grafo miniaudio`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la arquitectura, el modelo matematico temporal/DSP y el contrato FFI del secuenciador sample-accurate y el metronomo nativo de **Tunner** (`tunner_sequencer`), integrados directamente como nodos fuente dentro del grafo pull `miniaudio` (`libtunner_audio_engine`).

Al mover la base de tiempo musical del bucle de eventos de Dart (`Timer`) al ciclo muestra a muestra del hilo de audio en C11, el metronomo y la reproduccion de partituras (`TempoMap` en resolucion canonica `PPQ = 960`) comparten un unico transporte determinista (`play`, `pause`, `stop`, `seek`, `loop`). Esto elimina el jitter introducido por el sistema operativo y el recolector de basura, preserva la fase continua en cambios de tempo en `double` (por ejemplo `120.0 -> 137.5 BPM`), suprime clics por truncamiento de envolventes y opera con cero asignaciones dinamicas (`malloc`/`free`) y cero bloqueos en el callback de audio.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. Los temporizadores de Dart (`Timer` en `ScorePlaybackCoordinator` y `StudioMasterClockService`) dependen de la planificacion del sistema operativo y de la carga del isolate principal, generando desviaciones de varios milisegundos que degradan la precision pedagogica y la sincronizacion ritmica.
2. El metronomo y el secuenciador operaban en relojes independientes, provocando deriva relativa y ausencia de garantia de fase al variar el tempo o al activar bucles A-B.
3. Las notas y clics disparados fuera del grafo de audio no podian enrutarse de forma nativa hacia los buses en punto flotante, envios auxiliares y limitador look-ahead Master.

### 2.2 Fundamento Teorico / Fisico / Musical

1. **Resolucion Canonica PPQ 960:**
   Se adopta `PPQ = 960` ($2^6 \times 3 \times 5$), alineado con `lib/core/domain/theory/timing_constants.dart`. La duracion de un pulso de compas en ticks es:
   $$T_{\text{beat}} = \frac{960 \cdot 4}{\text{denominator}}$$
   De modo que en `4/4` o `3/4` equivale a `960` ticks, y en `6/8` a `480` ticks.

2. **Integracion Continua de `TempoMap` y Cambio de BPM sin Reinicio de Fase:**
   Sea $\tau(n) \in \mathbb{R}_{\ge 0}$ el acumulador continuo de ticks en la muestra $n$ a frecuencia de muestreo $f_s$. Para un tempo instantaneo en negras por minuto $B(\tau)$ (`double`), el incremento de ticks por muestra es:
   $$\Delta \tau(\tau) = \frac{B(\tau) \cdot \text{PPQ}}{60.0 \cdot f_s}$$
   - En segmentos `step`, $B(\tau) = B_0$ es constante y el paso temporal por muestra es exacto en precision IEEE-754 de 64 bits.
   - En segmentos `linear` entre $(t_0, B_0)$ y $(t_1, B_1)$, $B(\tau) = B_0 + (B_1 - B_0)\frac{\tau - t_0}{t_1 - t_0}$. La integracion por punto medio (RK2) dentro de cada muestra coincide con la solucion logaritmica cerrada de `TempoMap.ticksToMs`:
     $$\Delta t_{\text{sec}}(\tau) = \frac{60.0 \cdot (t_1 - t_0)}{\text{PPQ} \cdot (B_1 - B_0)} \ln\left(\frac{B(\tau)}{B_0}\right)$$
   - Al cambiar `BPM` en vivo (ej. `120.0 -> 137.5 BPM`), $\tau(n)$ **no se reinicia**: unicamente se actualiza $B$ para las muestras subsecuentes, preservando la fase fraccional dentro del pulso actual ($\phi = \operatorname{frac}(\tau / T_{\text{beat}})$).

3. **Sintesis de Metronomo Atonal Libre de Clics (Woodblock FM Chirp):**
   Coincidente con `PcmWavSynthesizer`, cada clic utiliza un barrido de frecuencia exponencial con componentes inarmonicos ($\varphi = 1.6180339887$, $e = 2.7182818284$):
   $$\phi(t) = 2\pi f_0 \tau_{\text{chirp}} \left(1 - e^{-t/\tau_{\text{chirp}}}\right), \quad x(t) = g \cdot e^{-t/\tau_{\text{decay}}} \cdot \frac{\sin(\phi) + 0.6\sin(\varphi\phi) + 0.4\sin(e\phi)}{2.0}$$
   Con $f_0 = 3800\text{ Hz}$ ($25\text{ ms}$) en *downbeat* y $f_0 = 2800\text{ Hz}$ ($18\text{ ms}$) en pulsos secundarios, ejecutado sobre un banco polifonico de 4 voces para que pulsos consecutivos a tempos altos nunca trunquen la cola del pulso previo.

4. **Sintesis Polifonica del Secuenciador y Envolvente Sin Clics:**
   Frecuencia afinada segun estandar A4 = 440 Hz (MIDI 69):
   $$f(m) = 440.0 \cdot 2^{(m - 69) / 12.0}$$
   Cada voz de las 32 disponibles aplica rampa de ataque lineal de $3.0\text{ ms}$ y liberacion lineal de $15.0\text{ ms}$ ($2.0\text{ ms}$ en *panic* por `pause`/`stop`/`seek`), garantizando transiciones continuas sin saltos en la derivada o amplitud.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Fuentes Nativas del Grafo):** El metronomo (`TUNNER_SOURCE_METRONOME = 5`) y el secuenciador (`TUNNER_SOURCE_SEQUENCER = 6`) operan como fuentes seleccionables en cualquier pista de `TunnerAudioEngine`, pasando por ganancia dB suavizada, paneo constante, sends, buses y limitador Master.
- **REQ-02 (BPM `double` Sin Reinicio de Fase ni Clics):** Cambiar el BPM (ej. `120.0 -> 137.5`) actualiza la tasa de avance de `tick_f` sin reiniciar la fase del pulso ni cortar el decaimiento de voces activas.
- **REQ-03 (Secuenciador con `TempoMap`):** Soporte de hasta `256` eventos de `TempoMap` (`step` y `linear`) y `4096` eventos de nota en `PPQ = 960`, cargados mediante doble buffer sin bloqueos.
- **REQ-04 (Transporte Unico Sample-Accurate):** Operaciones `play`, `pause`, `stop`, `seekToTick`, `seekToSample` y `setLoop(enabled, startTick, endTick)` ejecutadas sobre la misma base temporal por muestra.
- **REQ-05 (Telemetria y Verificacion de Jitter):** Anillo SPSC lock-free de eventos emitidos (`TunnerSeqEmittedEvent`) y snapshot atomico por *seqlock* (`TunnerSeqTransportSnapshot`) con error temporal `p99 <= 1.0 ms` (`<= 48` muestras a 48 kHz).
- **REQ-06 (Zero Allocations en Callback):** Cero llamadas a `malloc`, `calloc`, `realloc`, `free` o mutexes dentro de `tunner_sequencer_process_block` y la ruta de renderizado en tiempo real.

### 3.2 Casos de Borde y Condiciones de Error
- **Bucle A-B con notas activas:** Al cruzar `loop_end_tick`, toda voz cuya duracion exceda el limite del bucle pasa inmediatamente a liberacion suave (`2 ms`) para impedir notas colgadas, y `tick_f` conserva el sobrante fraccional (`tick_f - loop_end_tick`) al volver a `loop_start_tick` evitando deriva acumulada.
- **Seek a mitad de nota o de pulso:** `seekToTick` libera voces sonantes sin clic, alinea el cursor de eventos al primer evento con `start_tick >= target_tick`, y actualiza el contador de pulsos para evitar disparos duplicados.
- **Parametros invalidos o fuera de rango:** BPM no finito o fuera de `[20.0, 300.0]` se acota de forma segura; notas MIDI fuera de `0..127` o con duracion cero se descartan en la carga.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa Nativa (`native/engine/`)
- `native/engine/tunner_sequencer.h`: Constantes documentadas, enumeraciones ABI, estructuras POD (`TunnerSeqTempoEvent`, `TunnerSeqNoteEvent`, `TunnerSeqEmittedEvent`, `TunnerSeqTransportSnapshot`), y API exportada C11.
- `native/engine/tunner_sequencer.c`: Implementacion del motor temporal en PPQ 960, integrador de `TempoMap`, doble buffer de partitura/tempo, cola SPSC de comandos, anillo SPSC de eventos, generador woodblock de 4 voces y sintetizador polifonico de 32 voces.
- `native/engine/tunner_audio_engine.h` y `native/engine/tunner_audio_engine.c`: Embedding de `TunnerSequencer` dentro de `TunnerAudioEngine`, invocacion de `tunner_sequencer_process_block` una vez por chunk en `_tunner_process_chunk` y conexion de `TUNNER_SOURCE_METRONOME` / `TUNNER_SOURCE_SEQUENCER`.
- `native/engine/CMakeLists.txt` y `hook/build.dart`: Registro de `tunner_sequencer.c` dentro de la libreria compartida `tunner_audio_engine`.

### 4.2 Capa de Dominio y Datos en Dart
- `lib/features/audio_synthesizer/domain/i_sample_accurate_sequencer.dart`: Contrato de dominio puro (`ISampleAccurateSequencer`) y modelos inmutables (`SequencerNoteEvent`, `SequencerEmittedEvent`, `SequencerTransportSnapshot`, `SequencerTransportState`) sin dependencias de FFI ni Flutter.
- `lib/features/audio_synthesizer/data/native_sequencer_ffi.dart`: Implementacion `NativeSequencerFfi` sobre `@DefaultAsset('package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart')`, con integracion directa con `TempoMap` de `lib/core/domain/theory/tempo_map.dart`.
- `lib/features/sheet_music/domain/score_sequencer_adapter.dart`: Adaptador puro de dominio que proyecta `HierarchicalScore` (incluyendo partituras v1 legacy y v2 PPQ 960) y su `effectiveTempoMap` hacia `ISampleAccurateSequencer` preservando la direccion aciclica de dependencias (`sheet_music -> audio_synthesizer -> core/domain/theory`).

---

## 5. Criterios de Rendimiento y Benchmarking

- **Jitter Objetivo (Spike 004):** `p99 <= 1.0 ms` (`<= 48` muestras a `48000 Hz`) en la emision de pulsos de metronomo y eventos de nota, con cota observada de `<= 1` muestra (`<= 0.021 ms`) en dominio de muestras.
- **Consumo de CPU:** Bucle lineal por muestra sobre arrays preasignados; coste despreciable por bloque de 128 muestras (`< 0.1 ms` de tiempo de computo frente a `2.67 ms` de presupuesto).
- **Consumo de Memoria:** Estructuras estaticas dentro de `TunnerAudioEngine`; cero crecimiento de heap tras `tunner_engine_create`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] Pruebas unitarias e integracion FFI en `test/features/audio_synthesizer/a2_us_4_3_sequencer_metronome_test.dart`:
  - Metronomo como fuente del grafo `miniaudio` con transicion `120.0 -> 137.5 BPM` sin reinicio de fase, sin clics ni asignaciones en callback.
  - Secuenciador con `TempoMap` (`step` y `linear`) en el hilo de audio e integracion con `HierarchicalScore`.
  - Transporte unico sample-accurate (`play`, `pause`, `seek`, `loop`).
  - Verificacion determinista Spike 004: jitter `p99 <= 1.0 ms` (`<= 48` muestras a 48 kHz) en eventos y onsets PCM.
- [ ] Compilacion C11 sin warnings con `gcc -std=c11 -Wall -Wextra` y `clang -std=c11 -Wall -Wextra`.
- [ ] `dart format`, `flutter analyze`, tests de arquitectura (`test/core/architecture/`) y suite `test/features/audio_synthesizer/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Standard MIDI Files 1.0 Specification* (PPQ timing and tempo meta-events).
2. *ISO/IEC 9899:2011 (C11) - Section 7.17 Atomics (`<stdatomic.h>`).*
3. *Documentacion de `TempoMap` (`lib/core/domain/theory/tempo_map.dart`) y `ADR 0237`.*
4. *Spike 004: `docs/spikes/spike_004_sequencer_jitter.md`.*
