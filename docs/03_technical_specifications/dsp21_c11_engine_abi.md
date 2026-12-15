# DOC-DSP21-2026-001: Contrato público del ABI FFI del motor C11

- **Título Oficial:** Inventario del ABI C de `tunner_audio_engine.h`
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Mantenedor de Tunner
- **Issue:** [#667](https://github.com/Nicolas11Leon/Tunner/issues/667)
- **Plan:** [PLAN-F2-DSP21-2026-001](../01_implementation_plans/plan_dsp21_c11_engine_abi.md)

## 1. Resumen Ejecutivo

Este documento describe el contrato público expuesto por [`native/engine/tunner_audio_engine.h`](../../native/engine/tunner_audio_engine.h) para consumidores C y Dart FFI. Registra los tipos y valores ABI, agrupa todos los símbolos exportados y especifica ownership, capacidad, concurrencia y errores comprobables en la implementación actual.

La cabecera es la fuente de verdad para las firmas. Este inventario no propone ni autoriza cambios de ABI. La paridad de Dart se mantiene en `native_audio_engine_ffi.dart`, `native_audio_ffi_symbols.dart` y `native_audio_engine_bindings.dart`.

## 2. Contexto del Problema y Justificación

La API pública evolucionó con render por bloques, streaming, captura, clips y métricas. Sin un inventario mantenido, el consumidor puede confundir valores de enum, liberar memoria del motor con el allocator incorrecto o conservar punteros después de destruir la instancia.

La ABI usa tipos C de ancho fijo (`uint32_t`, `uint64_t`, `int32_t`, `float`), punteros opacos para el motor/secuenciador y buffers de muestras `float`. No se exponen layouts de pistas internas.

## 3. Especificación Funcional Detallada

### 3.1 Constantes y enumeraciones ABI

Capacidades públicas definidas en la cabecera:

| Constante | Valor | Contrato |
|---|---:|---|
| `MAX_TRACKS` | 16 | Índices válidos: 0–15. |
| `MAX_BUSES` | 4 | Índices válidos: 0–3. |
| `MAX_BLOCK_FRAMES` | 4096 | Máximo de cada chunk interno; render subdivide llamadas mayores. |
| `CMD_QUEUE_CAPACITY` | 1024 | Capacidad de la cola SPSC de comandos. |
| `PCM_RING_FRAMES` | 8192 | Capacidad por pista del ring PCM. |
| `MASTER_RING_FRAMES` | 65536 | Capacidad del ring de captura master. |
| `LIMITER_MAX_LOOKAHEAD` | 512 | Límite de look-ahead en muestras. |
| `MAX_POLY_VOICES` | 32 | Voces de sintetizador integradas. |
| `MAX_CLIP_SLOTS` | 32 | Slots de clips PCM. |

`TunnerSourceType` vale: `NONE=0`, `SINE=1`, `PCM_RING=2`, `CAPTURE_INPUT=3`, `CALLBACK=4`, `METRONOME=5`, `SEQUENCER=6`, `DECK_BUFFER=7`, `SYNTH_POLY=8`, `PCM_CLIPS=9`, `DRONE_CLIP=10`, `TIMELINE_CLIP=11`.

`TunnerFileStreamState`: `IDLE=0`, `RUNNING=1`, `EOF=2`, `ERROR=3`, `STOPPED=4`. `TunnerClipCategory`: `SFX_NOTE=0`, `DRONE=1`, `TIMELINE=2`, `CHANNEL=3`.

`TunnerEngineCommandType` es un protocolo numérico estable Dart→C: `NOP=0`; `SET_TRACK_GAIN_DB=1`, `SET_TRACK_PAN=2`, `SET_TRACK_MUTE=3`, `SET_TRACK_SOLO=4`, `SET_TRACK_ROUTE_BUS=5`, `SET_TRACK_SEND_DB=6`, `SET_TRACK_SOURCE_SINE=7`; `SET_BUS_GAIN_DB=8`, `SET_BUS_PAN=9`, `SET_BUS_MUTE=10`, `SET_BUS_SOLO=11`; `SET_MASTER_GAIN_DB=12`, `SET_MASTER_MUTE=13`, `SET_MASTER_LIMITER=14`; `SET_TRACK_EQ_BAND=15`, `SET_TRACK_EQ_BYPASS=16`, `SET_TRACK_FILTER=17`, `SET_TRACK_DELAY=18`, `SET_TRACK_TIME_PITCH=19`, `SET_TRACK_LOOP=20`; `SET_BUS_REVERB=21`, `SET_BUS_REVERB_MIX=22`; `TRIGGER_NOTE=23`, `STOP_POLY_NOTES=24`, `SET_TRACK_PAUSED=25`; `SET_MASTER_EQ_BAND=26`, `SET_MASTER_EQ_BYPASS=27`, `SET_MASTER_COMP_THRESHOLD=28`, `SET_MASTER_COMP_RATIO=29`, `SET_MASTER_COMP_BYPASS=30`, `SET_MASTER_MONO=31`, `SET_DEZIPPER_MS=32`, `SET_TRACK_SOURCE=33`, `SET_TRACK_BINAURAL_PANNER=34`, `SET_TRACK_SIDECHAIN_ROUTE=35`, `SET_TRACK_SIDECHAIN_DYNAMICS=36`, `SET_TRACK_SIDECHAIN_TIMES=37`.

No renumerar ni reutilizar IDs sin migración coordinada C/Dart y actualización de pruebas ABI.

### 3.2 Estructuras públicas

| Tipo | Campos y layout | Ownership / uso |
|---|---|---|
| `TunnerEngineCommand` | `uint32_t type,target_id,aux_id,value_u1`; `float value_f1,value_f2`. POD; 24 bytes bajo el ABI C usual con alineación de 4. | El llamador conserva su instancia. `enqueue_command` copia el valor a la cola antes de retornar. |
| `TunnerEngineMeters` | Cinco `uint64_t`: `sequence`, `processed_frames`, `callback_count`, `command_queue_dropped`, `capture_overruns`; ocho `float` de master/limitador/reserva; `track_peak[16]`; `bus_peak[4]`. | `get_meters_ptr` presta una referencia interna válida solo durante la vida del motor. Preferir `read_meters` para snapshot de salida del llamador. |
| `TunnerEngineLatencyInfo` | Cinco `uint32_t`: tasas/configuración/periodo y `playback_available`. | El llamador reserva el struct; `read_latency_info` lo llena. El periodo reportado no equivale a latencia acústica total. |
| `TunnerAudioEngine` | Opaco. | `create` entrega ownership; `destroy` detiene hardware y libera todo el estado asociado. |
| `TunnerSequencer` | Tipo opaco definido en `tunner_sequencer.h`. | `get_sequencer` devuelve puntero prestado, válido hasta destruir el motor. No liberar directamente. |
| `TunnerTrackPullCallback` | `void(user_data, out_left, out_right, frame_count, sample_rate)`. | Se invoca en el camino de render. Sus buffers pertenecen al motor; callback y `user_data` deben seguir válidos mientras estén registrados. Debe ser realtime-safe. |

Los tipos reflejados por Dart (`TunnerEngineMetersStruct` y `TunnerEngineLatencyInfoStruct`) deben conservar el orden, ancho y anotaciones FFI de los campos C. Cualquier cambio exige validar `sizeof`, alineación y offsets en todas las plataformas soportadas.

### 3.3 Inventario completo de funciones exportadas

El prototipo exacto de cada símbolo vive en la cabecera enlazada arriba. Esta tabla enumera todos los exports de esa cabecera y su contrato operativo.

| Grupo | Símbolos | Contrato resumido |
|---|---|---|
| Ciclo de vida | `tunner_engine_create`, `tunner_engine_destroy`, `tunner_engine_has_miniaudio`, `tunner_engine_is_running` | Crear/destruir handle; consultar soporte del backend y estado de duplex. `create` puede devolver `NULL`; las funciones void no dan código de error. |
| Dispositivos | `tunner_engine_get_playback_device_count`, `tunner_engine_get_playback_device_info`, `tunner_engine_reconfigure`, `tunner_engine_select_output_device`, `tunner_engine_select_cue_output_device`, `tunner_engine_start_duplex`, `tunner_engine_stop_duplex` | Enumerar/configurar salida, reconfigurar y arrancar/detener duplex. Los buffers de nombre/ID pertenecen al llamador y su longitud se pasa explícitamente. En la implementación actual `out_id` recibe el mismo nombre que `out_name`; la selección también compara por nombre, así que no es un identificador estable de hardware. El arranque devuelve 0 o error del backend; sin miniaudio devuelve `-100`. |
| Comandos y fuente | `tunner_engine_enqueue_command`, `tunner_engine_enqueue_scalar`, `tunner_engine_set_track_pull_callback`, `tunner_engine_set_track_source_type`, `tunner_engine_set_track_paused` | Publicar cambios, registrar fuente y controlar pista. La cola es SPSC; no invocar sus productores desde varios hilos sin serialización externa. `enqueue_command`: 0 éxito, `-1` parámetros inválidos, `-2` cola llena y contador de drops incrementado. |
| PCM y buffers de pista | `tunner_engine_write_track_pcm`, `tunner_engine_load_track_buffer`, `tunner_engine_seek_track`, `tunner_engine_get_track_loop`, `tunner_engine_set_track_loop_region` | Escribir frames PCM, cargar buffer de pista, buscar posición, leer loop o publicar una región de frames [inicio, fin). Tras cambiar la región de streaming se debe buscar de nuevo para descartar audio pendiente. PCM usa punteros prestados por la llamada y copia al ring; load copia para vida del motor. Lecturas/escrituras de ring devuelven frames procesados cuando aplica. |
| Streaming de archivo | `tunner_engine_start_file_stream`, `tunner_engine_stop_file_stream`, `tunner_engine_get_file_stream_state`, `tunner_engine_get_file_stream_buffered_frames`, `tunner_engine_seek_file_stream`, `tunner_engine_set_file_stream_loop`, `tunner_engine_analyze_file_tempo`, `tunner_engine_read_file_key_samples` | Decodificar localmente en worker y ring acotado; seek/loop se aplican fuera del callback. Start devuelve 0 o códigos `-1..-6` documentados en §3.4. La ruta se copia; el caller puede liberar su string tras el retorno. Stop une y libera el worker. |
| Preescucha | `tunner_engine_set_split_cue` | Publica el modo y la máscara de pistas. La salida física usa cue en L y master mono en R; la captura conserva el master estéreo. Devuelve 0 o -1 por handle o máscara inválida. |
| Captura | `tunner_engine_read_capture_pcm`, `tunner_engine_set_master_capture_enabled`, `tunner_engine_read_master_pcm` | Consumir ring de entrada o salida master. La cantidad devuelta es el número de frames leídos; el consumidor debe tolerar lecturas parciales/vacías. Los buffers destino son del llamador. |
| Render | `tunner_engine_render_block`, `tunner_engine_render_block_planar` | Render determinista por bloque. El interleaved recibe `frame_count*2` floats; planar recibe arrays L/R de `frame_count`. El caller provisiona buffers para todos los frames; el grafo subdivide en chunks internos de hasta `MAX_BLOCK_FRAMES`. Planar devuelve 0 o `-1`; la función interleaved es void. Captura es opcional (`NULL`). |
| Métricas y capacidades | `tunner_engine_get_meters_ptr`, `tunner_engine_read_meters`, `tunner_engine_read_latency_info`, `tunner_engine_get_command_queue_capacity`, `tunner_engine_get_lookahead_samples`, `tunner_engine_get_sequencer` | Consultas de métricas/capacidad y acceso prestado al secuenciador. `read_meters` copia snapshot al struct del caller; `read_latency_info` puede devolver `-1` si el snapshot no es consistente. |
| Síntesis polifónica | `tunner_engine_trigger_note`, `tunner_engine_stop_poly_notes`, `tunner_engine_get_active_synth_voice_count` | Disparar nota/soltar voces sin asignación en render y consultar número de voces activas. |
| Clips PCM | `tunner_engine_play_pcm_clip`, `tunner_engine_stop_clip_slot`, `tunner_engine_stop_clips_by_category`, `tunner_engine_stop_all_clips`, `tunner_engine_pause_clip_slot`, `tunner_engine_set_clip_gain`, `tunner_engine_set_clip_playback_rate`, `tunner_engine_seek_clip_slot`, `tunner_engine_is_clip_slot_active`, `tunner_engine_get_active_clip_count`, `tunner_engine_get_clip_playhead`, `tunner_engine_get_clip_state` | Cargar/controlar slots del pool. `play_pcm_clip` devuelve slot `[0,31]` o error negativo. El motor copia PCM y es dueño de la copia; slot/control usan IDs dentro del pool. Consultas devuelven estado/posición o valor neutro si el ID es inválido según implementación. |
| Decode de una sola vez | `tunner_engine_decode_file`, `tunner_engine_decode_memory`, `tunner_engine_free_buffer` | Decodificar a dos buffers float32 estéreo y entregar frames/tasa por out-params. Los buffers resultantes pertenecen al caller y se liberan exactamente una vez con `tunner_engine_free_buffer`; no usar `free`/`calloc` de Dart. |

### 3.4 Códigos de error verificables

Los códigos son propios de cada función; no existe un único enum de error para todo el ABI.

| Función / familia | Resultado negativo o especial comprobado |
|---|---|
| `enqueue_command` | `-1` handle/comando inválido; `-2` cola llena. |
| `start_duplex` | `-1` handle inválido; `-100` build sin miniaudio; otros errores negativos provienen del backend miniaudio. |
| `start_file_stream` | `-1` parámetros; `-2` ya hay stream; `-3` build sin miniaudio; `-4` reserva fallida; `-5` creación de hilo fallida; `-6` no se pudo encolar fuente. |
| `seek_file_stream` | `-1` argumentos/track; `-2` no existe stream; `-3` frame supera duración conocida. |
| `set_track_loop_region` | `0` éxito; `-1` handle, pista o intervalo habilitado inválido. Deshabilitar ignora los límites. |
| `set_file_stream_loop` | `-1` track/handle inválido; `-2` no existe stream. |
| `get_playback_device_info` | `0` índice disponible y buffers escritos cuando no son nulos; `-1` contexto/dispositivo/índice no disponible. `get_playback_device_count` devuelve 0 si la enumeración falla o miniaudio no está disponible. |
| `get_track_loop`, `load_track_buffer`, `seek_track`, `set_track_source_type`, `set_track_pull_callback`, `set_track_paused`, `write_track_pcm`, `read_capture_pcm`, `set_master_capture_enabled`, `read_master_pcm` | `-1` para handle, índice, puntero o entrada inválida, salvo operaciones de comandos como `set_track_paused` que propagan `-2` si la cola se llena. `load_track_buffer` usa `-2` si falla la asignación; `write_track_pcm` y las lecturas retornan frames aceptados/leídos en éxito. |
| `read_file_key_samples` | Análisis offline. Requiere capacidad de 66150 muestras float mono a 22050 Hz. Devuelve muestras escritas o `-1` argumentos/capacidad, `-2` sin miniaudio, `-3` archivo ilegible. El llamador conserva el buffer. |
| `analyze_file_tempo` | `-1` argumentos o capacidad de waveform inválidos; `-2` sin miniaudio; `-3` el decoder no abre el archivo; `0` BPM no confiable/no determinable; `1` análisis fiable con `out_bpm`. Escribe 96 bins RGB con capacidad de 288 a 4607 floats, o 1536 bins con capacidad de al menos 4608. |
| `trigger_note`, `stop_poly_notes` | Propagan `-1` si el handle es nulo y los códigos de `enqueue_scalar` (`-2` cola llena); 0 significa comando aceptado, no nota ya renderizada. |
| `read_meters`, `read_latency_info`, `render_block_planar` | `0` éxito y `-1` entrada inválida; latency info también usa `-1` para snapshot ocupado/inconsistente. |
| `play_pcm_clip` | `-1` entrada inválida; `-2` pool sin slot; `-3` reserva de buffers fallida. |
| Control de clip por slot | `stop_clip_slot`, `pause_clip_slot`, `set_clip_gain`, `set_clip_playback_rate`, `seek_clip_slot` | `0` aceptado; `-1` handle o slot fuera de `[0,31]`. Los controles de gain/rate limitan valores al rango implementado. |
| `decode_file` / `decode_memory` | `-1` entrada inválida o miniaudio no disponible; error de inicialización del decoder se propaga como código `ma_result`; éxito devuelve 0. |

Para el resto, consultar la función concreta en C: algunas retornan `-1` por entrada inválida, otras counts/slots, y las consultas sin error usan `0` o valores vacíos. No mapear cualquier valor no positivo a la misma condición sin comprobar el contrato del símbolo.

### 3.5 Ownership, memoria y concurrencia

- El motor es dueño del estado interno y de cualquier buffer que copia (`load_track_buffer`, `play_pcm_clip`, streaming). El caller no debe conservar punteros internos después de `destroy`.
- Buffers de entrada/salida usados solo durante una llamada son prestados; deben cubrir el número de frames solicitado y permanecer accesibles hasta el retorno.
- `decode_*` es la excepción de transferencia de ownership: cada buffer retornado debe liberarse con `tunner_engine_free_buffer`.
- La cola de comandos y los rings PCM/captura son SPSC. Los índices son atómicos; no son colas multi-productor.
- `render_block*` y el callback de dispositivo no deben asignar, bloquear ni hacer I/O. Funciones de dispositivo, creación/destrucción, decode y control de streams se llaman fuera del callback.
- Para callbacks registrados, removerlos o detener el motor antes de invalidar el callback o su `user_data`.
- Los punteros devueltos por `get_meters_ptr` y `get_sequencer` son prestados. `read_meters` copia a un struct del caller e intenta hasta ocho veces leer bajo el contador de secuencia; con punteros válidos retorna 0. `read_latency_info` devuelve `-1` si detecta una escritura concurrente o entradas inválidas.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. El ABI no se incorpora al dominio Dart; pertenece a infraestructura nativa y su adaptador.

### 4.2 Capa de Infraestructura / Datos

El header C conserva definiciones y prototipos. `dart:ffi` representa punteros como `Pointer<Void>` para handles opacos y traduce cada `uint32_t`, `int32_t`, `uint64_t`, `float` y cadena UTF-8 al tipo nativo correspondiente. Las estructuras C visibles se reflejan campo a campo; no se debe inferir layout a partir de clases Dart ordinarias.

Las APIs de secuenciador y efectos (`tunner_sequencer.h`, `tunner_dj_fx.h`) son contratos relacionados, pero no se duplican aquí como si fueran exports de `tunner_audio_engine.h`.

### 4.3 Capa de Presentación

Sin cambios. Ningún widget debe invocar FFI ni retener handles/buffers nativos.

## 5. Criterios de Rendimiento y Benchmarking

Esta documentación no cambia coste de CPU, memoria, latencia ni callback. Los límites de buffers y capacidades enumerados arriba describen el contrato existente y deben actualizarse junto con pruebas ABI si cambian.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cotejo por búsqueda de los `TUNNER_ENGINE_EXPORT` de la cabecera contra el inventario de §3.3.
- [x] Cotejo de constantes/enums/structs contra cabecera y binding Dart.
- [x] `git diff --check`.
- [ ] CI completa y secret scan verdes en el PR.

## 7. Referencias Técnicas

1. [`native/engine/tunner_audio_engine.h`](../../native/engine/tunner_audio_engine.h) — fuente normativa de tipos y firmas.
2. [`native/engine/tunner_audio_engine.c`](../../native/engine/tunner_audio_engine.c), [`tunner_audio_engine_devices.c`](../../native/engine/tunner_audio_engine_devices.c), [`tunner_audio_engine_clips.c`](../../native/engine/tunner_audio_engine_clips.c), [`tunner_audio_engine_stream.c`](../../native/engine/tunner_audio_engine_stream.c) — contratos de implementación y errores.
3. [`lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`](../../lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart), [`native_audio_ffi_symbols.dart`](../../lib/features/audio_synthesizer/data/native_audio_ffi_symbols.dart) y [`native_audio_engine_bindings.dart`](../../lib/features/audio_synthesizer/data/native_audio_engine_bindings.dart) — espejo Dart FFI.
4. [`native/engine/tunner_sequencer.h`](../../native/engine/tunner_sequencer.h) y [`native/engine/tunner_dj_fx.h`](../../native/engine/tunner_dj_fx.h) — cabeceras relacionadas fuera del alcance de este inventario.
