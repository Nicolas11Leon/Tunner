# DOC-DSP-13B-2026-001: Controles seguros de streaming nativo

## Metadatos del Documento

- **ID del Documento:** `DOC-DSP-13B-2026-001`
- **Título Oficial:** Extensión de FLAC, seek, loop y aislamiento de generación para DSP-13
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo

DSP-13B completa los controles básicos del productor de archivo de DSP-13A. Añade decodificación FLAC con miniaudio y operaciones seek/loop en tiempo de ejecución, conservando el callback sin bloqueos y la memoria de PCM acotada.

Cada discontinuidad de reproducción cambia una generación. El callback descarta datos publicados por generaciones previas y el único worker conserva la propiedad del decoder y aplica los seeks.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

DSP-13A inicia un decoder por pista y publica PCM a un ring SPSC. Sin un protocolo de generación, un seek puede dejar muestras antiguas en el ring o permitir que el worker publique un bloque leído antes del cambio de posición.

### 2.2 Fundamento Técnico

Las posiciones de seek se expresan en frames del PCM de salida del motor. Para sample rate `F_s`, un frame `n` representa `t = n / F_s` segundos. El ring sigue limitado a `TUNNER_ENGINE_PCM_RING_FRAMES`; staging no depende del tamaño del archivo.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento y Requerimientos

- **REQ-01:** WAV y FLAC válidos se decodifican al formato PCM estéreo f32 y frecuencia de salida del motor.
- **REQ-02:** Seek solicita una posición absoluta en frames sin acceder al decoder desde el hilo llamador.
- **REQ-03:** Un seek incrementa generación; frames de generaciones anteriores no llegan a la salida luego de aplicarse.
- **REQ-04:** El worker es el único propietario y usuario de `ma_decoder`; seek y loop se serializan en ese worker.
- **REQ-05:** Loop habilitado busca el frame inicial al EOF; loop deshabilitado publica EOF una sola vez.
- **REQ-06:** El render no realiza I/O, decodificación, asignaciones, mutex, espera ni bucles de espera.
- **REQ-07:** Stop y dispose unen al worker fuera del callback antes de liberar decoder y staging.
- **REQ-08:** Error de apertura, formato inválido o seek fallido produce estado observable de error.

### 3.2 Casos de Borde y Error

Cubrir archivo corrupto, archivo vacío, EOF parcial, seek al inicio/EOF/fuera de rango, seek repetido, loop durante producción, ring lleno/vacío, underflow y stop concurrente. Si la longitud está disponible y el target la excede, el API lo rechaza sin modificar la generación; si el decoder no informa longitud, el worker hace observable el fallo de seek.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Sin cambios; los controles pertenecen a infraestructura del motor.

### 4.2 Infraestructura

Un worker único por pista posee el decoder. El hilo de control publica una posición y una generación mediante atómicos. Antes de leer frames, el worker aplica la generación más reciente con `ma_decoder_seek_to_pcm_frame`. El callback compara la generación publicada con la solicitada y consume solo PCM de la generación activa; al cambiar generación, descarta el contenido viejo sin esperar. Loop es una bandera atómica que el worker lee al llegar a EOF. La ruta de archivo no añade trabajo bloqueante al render.

### 4.3 Presentación

Fuera de alcance; la integración del deck se rastrea en DSP-13 #658 y DJ-22 #902.

## 5. Criterios de Rendimiento y Benchmarking

- Memoria PCM sigue limitada al ring fijo y staging fijo por pista.
- Callback: cero I/O, malloc/free, mutex y espera según guard nativo.
- Seek/loop se aplican asincrónicamente en el worker; no se establece una cota de latencia de seek que el decoder/formato no garantice.

## 6. Plan de Pruebas y Validación (QA)

- [x] Fixtures válidos WAV y FLAC; archivo corrupto informa error.
- [x] Seek y loop con worker activo; render no consume bloques anteriores al seek.
- [x] EOF, underflow, cancelación/dispose y ring lleno probados; stop hace join fuera del callback.
- [x] Guard realtime sobre la ruta file-backed, que instrumenta asignación/liberación, mutex, I/O y nanosleep en el hilo de render.
- [ ] CI remota nativa completa.

## 7. Referencias Técnicas

1. API `ma_decoder_get_length_in_pcm_frames`, `ma_decoder_seek_to_pcm_frame` y `ma_decoder_read_pcm_frames` en miniaudio vendorizado.
2. Ring SPSC por pista en `native/engine/tunner_audio_engine_internal.h`.
