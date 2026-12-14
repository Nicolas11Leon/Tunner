# DOC-DSP-10-2026-001: Métricas nativas del periodo de búfer de audio

- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner

## 1. Resumen ejecutivo

La barra de estado ya calcula frames configurados divididos por la tasa de muestreo de la matriz. El resultado es un periodo teórico del callback, pero hasta ahora se presenta como “latencia” y no procede de un snapshot del motor C11. Esta especificación cambia la fuente y el nombre para describir lo que los datos realmente permiten afirmar.

El motor publicará una lectura acotada de la configuración C11 y, si el dispositivo está iniciado y el backend informa valores, de la tasa y el periodo interno de playback observados por miniaudio. La interfaz mostrará el tiempo de un periodo como **estimación** y explicará que no incluye las colas del sistema operativo, convertidores, DAC/ADC ni propagación acústica.

## 2. Contexto y fundamento

### 2.1 Planteamiento del problema

`AudioDeviceMatrixEntity.estimatedBufferLatencyMs` y la barra inferior usan `bufferSize / sampleRate` a partir de la matriz deseada. La aplicación no confirma que C11 aplique esos valores ni muestra el periodo interno de playback que el backend configuró. Tampoco existe un dato portable que mida la latencia acústica completa de ida y vuelta.

### 2.2 Modelo temporal

Para `N` frames y `fs` frames por segundo, el tiempo de un periodo es:

`T_ms = 1000 * N / fs`.

Los dos operandos deben pertenecer a la misma fuente: configuración del motor (`blockSize`, `sampleRate`) o dispositivo playback (`internalPeriodSizeInFrames`, `internalSampleRate`) reportado por miniaudio. Un periodo no equivale a round-trip, pues este depende de la captura, playback, buffers intermedios, convertidores, sistema operativo, driver y transductores.

## 3. Especificación funcional

- **REQ-01:** C11 ofrece en una llamada un snapshot con tasa/tamaño configurados y estado/tasa/periodo playback disponibles.
- **REQ-02:** La lectura es de intento único, consistente y no bloqueante; si la publicación cambia durante la lectura se informa indisponibilidad en vez de reintentar sin límite.
- **REQ-03:** La muestra de playback solo está disponible con un dispositivo iniciado y valores no nulos reportados por el backend.
- **REQ-04:** La interfaz prioriza el periodo playback reportado; si falta, muestra el periodo de callback configurado con una etiqueta distinta.
- **REQ-05:** La barra inferior y la consola maestra muestran frames, tasa, periodo calculado y procedencia. El literal identifica el valor como estimación.
- **REQ-06:** Ningún texto afirma medir latencia hardware, acústica o round-trip.
- **REQ-07:** El callback de audio no calcula, consulta ni publica nueva telemetría de latencia.

### 3.1 Casos de borde

Motor Dart/no nativo, dispositivo no iniciado, backend sin tasa o periodo interno, reconfiguración simultánea, sample rate cero y lectura durante publicación. No se divide por cero ni se conserva como “actual” un valor de hardware tras detener el dispositivo.

## 4. Diseño técnico

### 4.1 Dominio

Un DTO puro representa los valores configurados, los valores reportados para playback y su disponibilidad. Su estimador acepta una pareja frames/tasa de la misma fuente; no depende de Flutter ni de FFI.

### 4.2 Datos e infraestructura

C publica atomics de 32 bits para tasa y frames, protegidos por secuencia de escritura impar/par. El lector hace una lectura de secuencia antes y después: una lectura impar o diferente produce snapshot no disponible. El publicador corre al iniciar/detener/reconfigurar el dispositivo, fuera del callback. La ABI devuelve además la configuración C11 aunque no haya dispositivo físico.

Dart consume la ABI por `INativeAudioEnginePort`; el servicio de matriz expone el DTO a presentación. La UI no lee campos internos de `ma_device` ni sondea el motor a una frecuencia de audio.

### 4.3 Presentación

La barra inferior y el pie de la consola maestra comparten el formateador de telemetría. Ejemplo: `PERIODO PLAYBACK ESTIMADO: 256 frames • 48.0 kHz • 5.33 ms`. Si el backend no informa el periodo, el literal identifica “callback configurado”; si no hay motor nativo, muestra “datos C11 no disponibles”.

## 5. Rendimiento y limitaciones

El snapshot es constante, sin asignación nativa, y no añade instrucciones al callback. `T_ms` solo transforma un periodo de frames en duración. No incluye el periodo de captura ni todos los buffers internos; por tanto no puede usarse como latencia de monitorización o sincronización sin mediciones adicionales por plataforma.

## 6. QA

- [ ] Fórmula y emparejamiento de unidades con tasas/framing variados.
- [ ] Snapshot configurado con dispositivo ausente y snapshot playback válido/no válido.
- [ ] Lectura acotada durante una publicación concurrente y limpieza al detener.
- [ ] Barra y consola identifican fuente, estimación y “no disponible”.
- [ ] Analyzer, suites audio/arquitectura, límite LOC y CI completa.

## 7. Referencias

- [Issue #656: Métricas nativas del periodo de búfer](https://github.com/Nicolas11Leon/Tunner/issues/656).
- [ADR-0318](../04_adrs/0318_dsp10_native_latency_metrics.md).
- [API y contrato de device configuration de miniaudio vendorizado](../../native/engine/third_party/miniaudio.h).
