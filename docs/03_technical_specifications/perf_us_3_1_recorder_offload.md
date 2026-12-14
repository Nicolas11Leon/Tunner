# Especificación PERF-US-3.1: Offload del análisis tímbrico multipista

## Metadatos

- **ID del Documento:** `DOC-PERF-2026-553`
- **Estado:** Implementado; validación CI pendiente
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

`PracticeRecorderController.recordSampleForMultiTrack` registra afinación y también calcula el espectro armónico y RMS de cada ventana de audio en el mismo hilo. En una sesión multipista, estas operaciones pueden retrasar interacción y telemetría.

La solución conservará el registro síncrono de afinación y moverá el trabajo tímbrico a `IHeavyComputeRunner`. Cada controlador permitirá un análisis activo y un pendiente reemplazable por el más reciente; al detener, esperará el resultado retenido antes de serializar la toma.

## 2. Contexto y Fundamento

### 2.1 Estado actual

- `TunerAudioDspController` llama `recordSampleForMultiTrack` al procesar cuadros de pitch.
- El grabador calcula tiempo y añade `TimedPitchSample`, y luego llama sincrónicamente `HarmonicSeriesAnalyzer.analyze` y reduce las muestras para RMS.
- `TunerVmContext` ya recibe `IHeavyComputeRunner`; `StudioCompositionRoot` y `HeadlessCompositionRoot` cablean `IsolateHeavyComputeRunner` en producción.
- La comparación de pitches elimina llamadas a menos de 20 ms del punto anterior. El análisis tímbrico solo se hace con pitch audible y muestras PCM presentes.

### 2.2 Fundamento técnico

Un `Float64List` contiene $N \times 8$ bytes. La construcción de `TransferableTypedData` tiene costo O($N$) por copia inicial; una vez transferido, el envío del bloque a otro isolate es O(1). El receptor materializa el buffer una sola vez y construye allí la vista `Float64List` para calcular armónicos y RMS.

La cola conserva como máximo dos trabajos: uno en curso y uno pendiente. Si entra otro PCM durante el análisis, reemplaza el pendiente anterior (latest-wins); esto evita una cola creciente y prioriza el timbre más actual. Los puntos de afinación no se descartan.

## 3. Especificación Funcional

### 3.1 Requerimientos

- **REQ-01:** añadir inmediatamente un `TimedPitchSample` para cada entrada que supere los filtros actuales.
- **REQ-02:** para pitch audible con muestras PCM no vacías, ejecutar análisis armónico y RMS a través de `IHeavyComputeRunner`.
- **REQ-03:** capturar solo frecuencia, sample rate, timestamp, generación y `TransferableTypedData`; no capturar ViewModels, servicios ni objetos Flutter en el closure enviado.
- **REQ-04:** retener como máximo una operación activa y una operación pendiente; reemplazar el pendiente más antiguo y contabilizar cada reemplazo.
- **REQ-05:** añadir resultados a la pista espectral en orden de ejecución y usar el timestamp original de su pitch.
- **REQ-06:** al detener la grabación, drenar la operación activa y el último pendiente antes de crear la toma y guardarla.
- **REQ-07:** incrementar generación y descartar resultados obsoletos al iniciar, limpiar o disponer el controlador.
- **REQ-08:** mantener ausentes las muestras espectrales cuando falte PCM; no modificar el formato persistido ni el comportamiento de la pista de pitch.

### 3.2 Bordes y fallos

- El buffer vacío o menor que el mínimo útil no crea tarea tímbrica.
- Un fallo del runner se registra y no impide guardar el punto de pitch.
- Un resultado con generación anterior se descarta sin modificar la sesión actual.
- Si el worker está ocupado y ya hay un pendiente, este se reemplaza y el contador de descartes sube en uno.
- `dispose()` cancela el pendiente e invalida el activo; no espera por isolate que ya ejecuta cómputo puro.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Sin cambios en entidades de pitch o sesión. `HarmonicSeriesAnalyzer` sigue siendo un algoritmo Dart puro.

### 4.2 Datos / Infraestructura

Se reutiliza el contrato existente `IHeavyComputeRunner`. `TunerVmContext` lo inyecta en `PracticeRecorderController`, con `InlineHeavyComputeRunner` solo como fallback determinista de construcción directa y pruebas.

### 4.3 Presentación

El controlador añade pitch en el hilo que recibe el evento, prepara `TransferableTypedData`, agenda análisis y aplica el resultado al completar el runner. Una cola single-flight con una ranura latest-wins mantiene orden, cap de memoria y flush al stop. Un token de generación evita que análisis tardíos muten una toma posterior.

## 5. Rendimiento y Benchmarking

- Máximo 2 buffers de análisis residentes por controlador (activo + pendiente).
- No esperar análisis dentro de `recordSampleForMultiTrack`.
- Registrar duración del analizador, latencia de envío/resultado, porcentaje de pendientes reemplazados y retraso de un timer de UI en Spike 010.
- El criterio de rendimiento es cero crecimiento de cola; las entradas de pitch conservan todas las muestras aceptadas.
- Medición local de 100 ventanas de 1024 muestras/44.1 kHz: a 50 Hz se completaron 100/100, p50 2.684 ms y p95 3.985 ms; en ráfaga sin espera se reemplazaron 93 pendientes, el máximo de cola fue 2 y la equivalencia del centroid fue exacta. Ver limitaciones y datos completos en Spike 010.

## 6. Plan de Pruebas

- Comparar centroid y THD con la referencia actual para seno puro y mezcla de tres armónicos.
- Forzar un runner lento y verificar que tres cuadros producen un análisis activo y solo el más reciente pendiente.
- Verificar tiempo de captura, orden, guardado tras flush, no-PCM, error del runner, clear y dispose.
- Ejecutar suites de Practice Recorder, Flutter analyze, LOC/SCC y CI.

## 7. Referencias

1. [Dart `TransferableTypedData`](https://api.dart.dev/dart-isolate/TransferableTypedData-class.html)
2. [Dart `Isolate.run`](https://api.dart.dev/dart-isolate/Isolate/run.html)
3. `IHeavyComputeRunner` y `IsolateHeavyComputeRunner` del proyecto.
