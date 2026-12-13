# Plan PERF-US-3.1: Offload acotado de análisis tímbrico multipista

## Metadatos del Plan

- **ID del Plan:** `PLAN-PERF-2026-553`
- **Título de la Implementación:** Análisis tímbrico del grabador de práctica fuera del hilo UI
- **Fase del Proyecto:** Global, captura multipista y concurrencia de presentación
- **Estado:** En ejecución; implementación y spike medido, CI pendiente
- **ADR Relacionado:** [ADR-0298](../04_adrs/0298_practice_recorder_timbre_offload.md)
- **Documento Funcional Base:** [Especificación PERF-US-3.1 Recorder](../03_technical_specifications/perf_us_3_1_recorder_offload.md)

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario

Mantener la captura del punto de afinación inmediata y mover el análisis armónico y RMS de cada ventana PCM a `IHeavyComputeRunner`, conservando los timestamps y un límite estricto de memoria y trabajo pendiente.

### 1.2 Límites del Alcance

- **Incluido:** `PracticeRecorderController.recordSampleForMultiTrack`, inyección del runner existente desde `TunerVmContext`, conversión PCM a `TransferableTypedData`, una operación activa y un único pendiente reemplazable, drenaje al detener y descarte por generación al limpiar o disponer.
- **Excluido:** FFT/Chroma del afinador (#699), Auto-Tune TD-PSOLA del rack (#730), formato de la sesión, frecuencia de telemetría y cambios del motor de audio.

## 2. Dependencias y Tecnologías

- Dart/Flutter estable fijado por el proyecto; sin dependencias nuevas.
- Reutiliza `IHeavyComputeRunner`: producción inyecta `IsolateHeavyComputeRunner`; pruebas pueden inyectar un runner controlado.
- `TransferableTypedData` mueve el buffer entre isolates; su creación sigue siendo O(N) respecto a los bytes. La cola limita la memoria residente a una ventana activa y una pendiente.
- El trabajo no usa FFI, locks ni plugin Flutter.

## 3. Plan Paso a Paso

### Paso 1: Contrato de análisis y entrada
- [x] Pasar `IHeavyComputeRunner` al `PracticeRecorderController` desde `TunerVmContext`.
- [x] Mantener `TimedPitchSample` síncrono e inmutable.
- [x] Convertir PCM a `TransferableTypedData` y ejecutar analizador + RMS con solo datos primitivos capturados.

### Paso 2: Backpressure y ciclo de vida
- [x] Permitir una operación activa y una pendiente latest-wins; contar los pendientes reemplazados.
- [x] Mantener resultados secuenciales y asociados al timestamp de captura y generación de grabación.
- [x] Esperar el drenaje antes de crear la toma al detener; invalidar trabajos al limpiar o disponer.

### Paso 3: QA y rendimiento
- [ ] Verificar exactitud del timbre contra el cálculo actual para seno puro y mezcla armónica.
- [ ] Verificar reemplazo del pendiente, orden, timestamps, stop, clear y dispose.
- [x] Medir capacidad de procesamiento y retraso del event loop; registrar resultados en Spike 010.
- [ ] Ejecutar `flutter analyze --no-pub`, pruebas focalizadas, LOC/SCC y CI completo.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`origin/qa` al iniciar).
- **Mitigación:** revertir el commit de PERF-US-3.1; la ruta original síncrona puede restaurarse sin cambios de modelo ni formato de archivo.

## 5. Definition of Done

- [x] PCM analizado fuera del hilo UI en producción y resultados aplicados con orden/timestamp.
- [x] Cola y memoria acotadas; sin resultados obsoletos después de stop/clear/dispose.
- [ ] Equivalencia espectral, pruebas, análisis, LOC/SCC y CI en verde.
