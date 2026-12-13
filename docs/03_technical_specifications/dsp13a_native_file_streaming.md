# DOC-DSP-13A-2026-001: Productor nativo de PCM desde archivo

## Metadatos del Documento

- **ID del Documento:** `DOC-DSP-13A-2026-001`
- **Título Oficial:** Productor nativo de PCM desde archivo con memoria acotada
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo

Esta especificación define la primera etapa ejecutable del streaming local de pistas largas. Un trabajador nativo mantiene un decoder de archivo, solicita bloques PCM de tamaño fijo y publica muestras al ring SPSC existente; el callback de audio consume lo disponible sin bloquear.

La memoria PCM de reproducción queda limitada a los 8192 frames estéreo ya reservados por pista, más un bloque fijo de staging. El lector de archivos y la decodificación permanecen fuera del callback.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las rutas actuales decodifican el archivo completo a arrays PCM. El API `tunner_engine_write_track_pcm` publica al ring, pero modifica también el estado de la pista y carece de un productor file-backed con cierre coordinado.

### 2.2 Fundamento Técnico

Con 8192 frames estéreo `float32`, el ring existente ocupa `8192 × 2 × 4 = 65,536 bytes` y representa `8192 / 48000 = 170.67 ms` a 48 kHz. La capacidad equivale a `TUNNER_ENGINE_PCM_RING_FRAMES / sample_rate` segundos; no crece con el tamaño del archivo. El staging usa 1024 frames porque es una octava del ring (`8192 / 8`), ocupa `1024 × 2 × 4 = 8192 bytes`, y cubre `1024 / 48000 = 21.33 ms` de audio a 48 kHz. La memoria PCM máxima por pista con productor es así `65,536 + 8,192 = 73,728 bytes`, sin contar estructuras internas acotadas del decoder.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** El decoder lee archivo en bloques PCM f32 estéreo a la frecuencia de salida del motor.
- **REQ-02:** El callback no abre/lee archivos, decodifica, asigna, adquiere locks ni espera.
- **REQ-03:** El productor es único por pista y publica únicamente los frames que quepan en el ring SPSC.
- **REQ-04:** Si no hay espacio, el productor espera mediante una primitiva que cede CPU al SO; no gira en un bucle activo.
- **REQ-05:** Start, stop, EOF, error y destrucción tienen estados atómicos o coordinación equivalente; el decoder no se libera hasta que el trabajador termina.
- **REQ-06:** La memoria PCM residente es independiente de la duración del archivo.
- **REQ-07:** Se conserva el underflow como silencio en el callback, con contador/estado consultable fuera del callback si el contrato existente lo permite.
- **REQ-08:** El módulo de streaming forma parte de los dos manifiestos de build nativa (`native/engine/CMakeLists.txt` y `hook/build.dart`) para todas las plataformas soportadas.

### 3.2 Casos de Borde y Error

Archivo ilegible o formato no soportado produce error y libera recursos; EOF parcial publica los frames finales exactamente una vez; stop durante backpressure despierta o limita la espera; pista más larga de 50 MB no aumenta buffers PCM; underflow produce silencio; ring full aplica backpressure solo al trabajador.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Sin cambios: el contrato es infraestructura del motor de audio nativo.

### 4.2 Infraestructura

Un productor por pista posee el `ma_decoder` y staging buffer. El callback sigue siendo el consumidor SPSC del ring. Las transiciones `NONE`/`PCM_RING` se envían por la cola de comandos existente para que el callback las aplique en su propio ciclo. El propietario solicita stop, el trabajador verifica la bandera cada vez que cede el procesador por 1 ms cuando el ring está lleno, luego el propietario une el hilo y destruye decoder y buffers. No se permite llamar a join ni bloquear desde render. La espera de 1 ms limita la reacción al stop bajo backpressure sin spin polling.

### 4.3 Presentación

Fuera de alcance; la integración DJ pertenece a #902.

## 5. Criterios de Rendimiento y Benchmarking

- Ring: 65,536 bytes por pista en estéreo f32, calculado con la capacidad actual de 8192 frames.
- Staging: 1024 frames estéreo f32 (8192 bytes, 21.33 ms a 48 kHz), una octava de la capacidad del ring.
- Callback: cero I/O, asignaciones, locks o espera, verificado con guardas nativas.
- Productor: consumo de CPU cercano a cero bajo backpressure por espera del SO.

## 6. Plan de Pruebas y Validación

- [ ] Archivo sintético PCM y archivo comprimido soportado, validando frames y conversión de frecuencia/canales.
- [ ] EOF exacto y parcial, error de apertura/lectura, stop y destrucción concurrente.
- [ ] Archivo superior a 50 MB con medición de memoria PCM acotada.
- [ ] Callback con guardas de I/O, allocator, mutex y render realtime existentes.
- [ ] Build nativo en las plataformas CI aplicables.

## 7. Referencias Técnicas

1. API `ma_decoder_read_pcm_frames` y `ma_decoder_seek_to_pcm_frame` de la copia miniaudio vendorizada en `native/engine/third_party/miniaudio.h`.
2. Ring SPSC por pista: `TunnerPcmRing` y `TUNNER_ENGINE_PCM_RING_FRAMES` en `native/engine/tunner_audio_engine_internal.h` y `tunner_audio_engine.h`.
