# ADR 0239: Secuenciador Sample-Accurate y Metronomo Integrados en el Grafo Nativo

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.3`, Issue `#343`, ADR `0237`, Spike `spike_004_sequencer_jitter`

## Contexto
La auditoria forense v2 evidencio que la temporizacion musical de Tunner dependia de `Timer` y `Stopwatch` en el hilo de eventos de Dart (`ScorePlaybackCoordinator`, `StudioMasterClockService`), acoplados a reproduccion por buffers completos. Ese diseno introducia deriva por cuantizacion del bucle de eventos (jitter de 5 a 30 ms bajo carga de UI o GC), desincronizacion entre el metronomo y las notas de la partitura, y saltos de fase o artefactos audibles al variar el tempo en vivo.

Con el grafo pull nativo `miniaudio` implementado en `A2-US-4.2` (`ADR 0237`), se evaluaron dos alternativas para la secuenciacion y el metronomo:
- (a) Mantener la planificacion de eventos rítmicos y notas en Dart (`Timer` / `Isolate`) enviando disparadores en tiempo real hacia C por FFI en cada pulso o nota.
- (b) Integrar un secuenciador de partitura con soporte de `TempoMap` (PPQ = 960), un generador de metronomo por acumulador continuo de fase `double` y un transporte unificado (`play`, `pause`, `stop`, `seek`, `loop`) directamente dentro del motor C11 (`tunner_sequencer.h` / `tunner_sequencer.c`), ejecutado muestra a muestra dentro de `tunner_engine_render_block` y conectado como fuentes nativas (`TUNNER_SOURCE_METRONOME`, `TUNNER_SOURCE_SEQUENCER`) del grafo pull.

## Decision
Se adopta la opcion **(b)**: implementar el secuenciador y el metronomo dentro del grafo de audio nativo C11 (`libtunner_audio_engine`) mediante:
1. Un reloj de transporte unico por muestra (`TunnerSequencer`) avanzado muestra a muestra dentro de `_tunner_process_chunk` antes de extraer las pistas, garantizando deriva cero entre el metronomo y la partitura.
2. Evaluacion exacta de `TempoMap` (tramos `step` y rampas `linear` con integracion logaritmica en `double`) en PPQ = 960, junto con ajuste dinamico de BPM `double` sin reinicio de fase (`tick_f` continuo).
3. Sintesis atonal de bloque de madera (woodblock) con envolvente polifonica de 4 voces para el metronomo y banco polifonico de 32 voces con envolvente ataque/liberacion suave para las notas del secuenciador, evitando clics digitales y truncamientos en cambios de tempo o bucle.
4. Doble buffer sin bloqueos para carga de `TempoMap` y notas, cola SPSC lock-free de comandos de transporte (`<stdatomic.h>`), y anillo SPSC de eventos emitidos con posicion exacta en muestras y marca teorica para verificacion determinista de jitter (`p99 <= 1.0 ms`).
5. Desacoplamiento en Dart mediante el puerto de dominio puro `ISampleAccurateSequencer`, la implementacion FFI `NativeSequencerFfi` y el adaptador `ScoreSequencerAdapter` para evitar ciclos entre `features/audio_synthesizer` y `features/sheet_music`.

## Consecuencias
- **Positivas:**
  - Jitter acustico en dominio de muestras acotado a `<= 1` muestra (`<= 0.021 ms` a 48 kHz), muy por debajo del presupuesto de `1.0 ms` (`48` muestras) establecido en Spike 004.
  - Cambios de BPM `double` (ej. `120.0 -> 137.5`), pausas, saltos (`seek`) y bucles (`loop`) exactos a la muestra sin clics ni asignaciones dinamicas en el callback.
  - El metronomo y el secuenciador heredan nativamente ganancia en dB suavizada, paneo de potencia constante, mute/solo, buses, envios auxiliares y limitador look-ahead Master.
- **Negativas / Riesgos:**
  - Capacidad estatica preasignada (`4096` notas, `256` eventos de tempo) para garantizar cero `malloc` en tiempo real; partituras mayores deben particionarse en ventanas si superan ese limite.
  - Incrementa la superficie ABI FFI dentro de `libtunner_audio_engine`, exigiendo sincronizacion estricta entre `tunner_sequencer.h` y `native_sequencer_ffi.dart`.
