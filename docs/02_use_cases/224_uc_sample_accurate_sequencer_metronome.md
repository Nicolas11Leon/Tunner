# Caso de Uso 224: Secuenciador Sample-Accurate y Metronomo dentro del Grafo de Audio

- **ID:** `UC-224`
- **Historia Relacionada:** `A2-US-4.3` (`#343`)
- **Actor Principal:** Sistema de Reproduccion y Estudio de Tunner (Dart / `NativeSequencerFfi`)
- **Actores Secundarios:** Motor Nativo Pull (`tunner_audio_engine`), Callback Real-Time (`miniaudio`), `TempoMap` / `HierarchicalScore`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Control["Controlador Dart (Score / Metronomo)"]
    Callback["Hilo Audio Real-Time (miniaudio)"]
    Grafo["Grafo Pull (Tracks -> Buses -> Master)"]

    subgraph Secuenciador["tunner_sequencer (C11)"]
        UC1(("UC-224.1: Cargar Score y TempoMap"))
        UC2(("UC-224.2: Controlar Transporte (Play/Pause/Seek/Loop)"))
        UC3(("UC-224.3: Ajustar BPM double sin Reinicio de Fase"))
        UC4(("UC-224.4: Sintetizar Metronomo y Notas por Muestra"))
        UC5(("UC-224.5: Emitir Eventos SPSC y Snapshot"))
    end

    Control --> UC1
    Control --> UC2
    Control --> UC3
    Control --> UC5
    Callback --> UC4
    UC4 --> Grafo
    UC4 --> UC5
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Dart as NativeSequencerFfi (Dart)
    participant Bank as Doble Buffer TempoMap/Score
    participant SPSC as Cola SPSC Transporte (<stdatomic.h>)
    participant Seq as tunner_sequencer_process_block (C11)
    participant Graph as tunner_engine_render_block (Grafo Pull)
    participant Ring as Anillo SPSC Eventos (C -> Dart)

    Dart->>Bank: Escribir TempoMap y notas PPQ 960 en banco inactivo
    Note over Bank: Publicacion atomica pending_swap (release)
    Dart->>SPSC: Encolar PLAY / SET_LOOP / SET_BPM(137.5)
    Graph->>Seq: process_block(frames) una vez por chunk
    Seq->>Bank: Adquirir nuevo TempoMap/Score si pending_swap == 1
    Seq->>SPSC: Drenar comandos de transporte y BPM sin bloqueos
    loop Por cada muestra i = 0 .. frames - 1
        Seq->>Seq: Evaluar BPM(tick_f) desde TempoMap o override double
        Seq->>Seq: Avanzar tick_f sin reiniciar fase
        Seq->>Seq: Verificar Loop Wrap / NoteOn / NoteOff / Beat en muestra i
        Seq->>Ring: Escribir TunnerSeqEmittedEvent(sample_position, expected_sample)
        Seq->>Seq: Mezclar Woodblock (4 voces) y Synth Score (32 voces)
    end
    Graph->>Graph: Pull TUNNER_SOURCE_METRONOME y TUNNER_SOURCE_SEQUENCER -> Pistas -> Buses -> Master
    Dart->>Ring: drainEmittedEvents() para telemetria y verificacion de jitter
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- El motor `TunnerAudioEngine` fue inicializado mediante `tunner_engine_create(sampleRate, blockSize)`.
- Las pistas asignadas al metronomo y al secuenciador han sido vinculadas a `TUNNER_SOURCE_METRONOME` y `TUNNER_SOURCE_SEQUENCER`.
- Las notas de la partitura estan expresadas en ticks absolutos `PPQ = 960` con `TempoMap` valido (evento ancla en `tick = 0`, `bpm > 0`).

### Postcondiciones
- Cada pulso del metronomo y cada inicio/fin de nota se producen en la muestra exacta `i` dentro del bloque de audio, con jitter `p99 <= 1.0 ms` (`<= 48` muestras a 48 kHz).
- Los cambios de BPM `double` preservan la fase fraccional del pulso actual sin saltos, reinicios ni clics acusticos.
- El callback de audio concluye sin asignaciones dinamicas (`malloc`/`free`) ni bloqueos (`mutex`).

---

## 4. Flujo Principal

1. Dart convierte `HierarchicalScore` y su `TempoMap` a eventos `PPQ = 960` y los carga en el doble buffer del secuenciador nativo.
2. Dart configura el metro (`numerator`/`denominator`), activa bucle A-B opcional y encola el comando `PLAY`.
3. En cada bloque de audio, `_tunner_process_chunk` invoca `tunner_sequencer_process_block(&engine->sequencer, frames)` antes de leer las pistas.
4. El secuenciador aplica cambios pendientes de banco, drena comandos SPSC de transporte y avanza `tick_f` muestra a muestra.
5. En cada muestra `i` en que `tick_f` cruza un pulso o una nota (`noteOn`/`noteOff`) o el fin del bucle (`loop_end_tick`), dispara las envolventes en el indice exacto `i` y registra el evento en el anillo SPSC de telemetria.
6. Las pistas del grafo pull extraen los buffers pre-renderizados del metronomo y del secuenciador y aplican dB, rampas, paneo, sends, buses y limitador Master.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Cambio de BPM en vivo, ej. `120.0 -> 137.5`):** Si llega `TUNNER_SEQ_CMD_SET_BPM` durante reproduccion, el secuenciador actualiza el tempo activo manteniendo `tick_f` y el ancla de muestra exacta sin reiniciar `beat_phase` ni cortar colas de clics previos.
- **FA-02 (Pausa y Reanudacion):** Al recibir `PAUSE`, las voces activas realizan un desvanecimiento de `2 ms` y se conserva `tick_f` y `sample_position`; al reanudar `PLAY`, continua exactamente en la muestra siguiente.
- **FA-03 (Seek durante reproduccion):** Al recibir `SEEK_TICK` o `SEEK_SAMPLE`, se silencian suavemente las voces activas, se reposiciona `tick_f`, se reubica el indice de evento por busqueda binaria O(log N) y se continua en la nueva posicion.
- **FA-04 (Desbordamiento de anillo de eventos):** Si Dart no drena `event_ring`, el secuenciador descarta eventos de telemetria nuevos incrementando `event_ring_dropped` sin bloquear ni detener el audio.
