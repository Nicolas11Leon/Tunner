# DOC-DJ-22-2026-001: Reproducción file-backed en los Decks DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-DJ-22-2026-001`
- **Título Oficial:** Carga y análisis por bloques de pistas DJ locales
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo

Los Decks DJ cargan actualmente archivos locales a un arreglo completo de bytes y luego generan arreglos PCM para el grafo nativo. Esta ruta duplica memoria y hace que el tiempo de inicio y la memoria crezcan con la duración del audio. La especificación conecta el productor file-backed ya integrado en DSP-13A y añade análisis incremental de tempo.

El reproductor usa un decoder nativo por archivo, un staging fijo y el ring SPSC de la pista. El análisis C11 abre su propio decoder en un Isolate, procesa PCM en bloques y acumula solo el historial y las sumas necesarias para correlacionar el onset a los tempos admitidos. El estimador Dart existente permanece como referencia de paridad.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

`DjVmTrackLoaderController` materializa el archivo mediante el repositorio de bytes. Después, `DjDeckAudioService` puede volver a leer el path completo y `OfflineWavDecoder` produce canales PCM completos antes de `loadTrackBuffer`. El pico incluye bytes del archivo, PCM mono/stéreo y copias de carga.

### 2.2 Fundamento Teórico

El estimador de referencia genera RMS en ventanas de 512 frames cada 128 frames. Para cada RMS e[m], el onset es max(0, e[m] - e[m-1]). La autocorrelación para lag L es la suma de onset[m] * onset[m+L], dividida por (N-L), para tempos entre 60 y 180 BPM. En streaming, al recibir onset[m], se suma onset[m] * onset[m-L] a cada acumulador. Basta conservar los últimos Lmax onsets y una suma por lag; el estado no crece con la duración.

Los valores 512/128 y el rango 60–180 BPM coinciden con `BpmBeatTrackerEngine`; se mantienen para que la comparación con el estimador actual sea equivalente, no por una ventana arbitraria nueva.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** Para paths locales accesibles, iniciar `tunner_engine_start_file_stream` sin llamar `readAsBytes` ni crear un PCM proporcional al archivo.
- **REQ-02:** Usar la API FFI de start/stop/state/seek/loop del engine C11; operaciones de archivo ocurren en el worker nativo, nunca en el callback.
- **REQ-03:** Decodificar para análisis en bloques de tamaño fijo fuera de UI y conservar como máximo el historial de onset hasta el lag máximo más los acumuladores de autocorrelación.
- **REQ-04:** El resultado de BPM usa el mismo rango, prior y refinamiento parabólico que el estimador de referencia; un archivo silencioso/corto entrega BPM desconocido o el BPM provisto por metadata.
- **REQ-05:** Una generación por carga impide que resultados de análisis o audio obsoleto actualicen el deck después de seek/replace/stop.
- **REQ-06:** Si no existe un path legible (picker de bytes, web o asset embebido), mantener la ruta actual basada en bytes con su límite explícito.
- **REQ-07:** Los decks A/B tienen lifecycle separado; seek y loop actúan sobre el stream correspondiente.

### 3.2 Casos de Borde y Error

Path inválido, permisos revocados o archivo borrado producen error observable y dejan el deck silenciado. Un archivo sin suficientes transientes no inventa un BPM medido. Seek reinicia la generación del análisis; un loop puede conservar la estimación completada. Cancelación durante lectura libera decoder/worker fuera del callback. El fallback de bytes no se usa como ruta silenciosa para archivos locales mayores de 50 MB.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

El deck recibe un resultado de análisis inmutable y eventos de progreso/error. El dominio conserva los tipos y contratos puros de Dart; la matemática incremental de producción reside en el worker nativo C11 detrás de FFI.

### 4.2 Datos / Infraestructura

La implementación nativa expone wrappers Dart para el contrato existente del engine y un analizador file-backed. El análisis se invoca en un Isolate, abre su propio decoder y lee PCM por bloques; el acumulador C11 conserva historial acotado y una tabla de autocorrelación. El playback usa el productor file-backed por deck. La sustitución incrementa la generación y descarta la publicación del trabajo anterior.

### 4.3 Presentación

El loader conserva título, duración y waveform resumida. La vista recibe resultados de análisis cuando estén disponibles, sin esperar la decodificación completa ni bloquear interacción.

## 5. Criterios de Rendimiento y Benchmarking

- Memoria de playback: ring PCM fijo y staging fijo de DSP-13A por deck.
- Memoria de análisis: (O(ell_{max})) onsets y acumuladores de lag, independiente de la duración.
- Callback: cero I/O, malloc/free, locks o espera.
- Reproducir una pista >50 MB no debe provocar una copia completa Dart bytes/PCM.

## 6. Plan de Pruebas y Validación

- Comparar análisis incremental C11 y estimador batch con señales deterministas a BPM conocidos y varios tamaños de bloque.
- Probar WAV y FLAC, EOF, path inválido, loop, seek, cancel, stop, archivo sustituido y dos decks simultáneos.
- Medir bytes residentes de buffers de análisis y playback antes/después de procesar un fixture largo.
- Ejecutar guards C11, tests DJ/beat tracking, análisis, import graph y CI remota completa.

## 7. Referencias Técnicas

1. `BpmBeatTrackerEngine` y su fórmula de flujo de energía.
2. Contrato file-backed de `tunner_audio_engine.h` (DSP-13A/DSP-13B).
