# Especificación Técnica: Rendimiento, Fluidez y Optimización Integral (DOC-PERF-2026-001)

## Metadatos del Documento

- **ID del Documento:** `DOC-PERF-2026-001`
- **Título Oficial:** Especificación de Presupuestos de Rendimiento, Hidratación Perezosa y Pipeline Off-Main-Thread
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-07`
- **Última Modificación:** `2026-12-07`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define los presupuestos de rendimiento, patrones de hidratación perezosa, aislamiento de renderizado y descarga de procesamiento pesado fuera del hilo principal para **Tunner**. Todas las optimizaciones preservan el 100% de las funcionalidades de la plataforma (Afinador, Consola DJ, Rack Modular, Bóveda de Medios, Partituras SMuFL, Estudios Simulables, Suite Pedagógica, Terminal OS y MCP) bajo operación 100% Offline-First.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
El crecimiento funcional de Tunner introdujo cuatro vectores de sobrecarga medibles:
1. Instanciación temprana de 4 ViewModels y handles FFI duplicados durante el arranque en frío.
2. Rebuilds completos de `Scaffold` a 30 Hz en Consola DJ y Bóveda de Medios.
3. Síntesis/decodificación WAV, parseo de `bravura_metadata.json` y análisis armónico síncronos en el hilo UI.
4. Retención duplicada de buffers PCM (`Float64List` + `Uint8List`) y crecimiento $O(N^2)$ en `DjLiveMixRecorderEntity.appendChunk()`.

### 2.2 Fundamento Técnico
- **Presupuesto de cuadro (Frame Budget):** A 60 FPS el presupuesto es $16.67\text{ ms}$; a 120 FPS es $8.33\text{ ms}$. Ninguna operación de E/S, decodificación WAV o análisis DSP debe exceder $4\text{ ms}$ en el hilo principal.
- **Complejidad de grabación en vivo:** La inserción de chunks de mezcla debe mantenerse en $O(1)$ amortizado para evitar degradación cuadrática en sesiones prolongadas.
- **Representación PCM en RAM:** `Float32List` ($4\text{ bytes/muestra}$) provee $> 144\text{ dB}$ de rango dinámico y reduce a la mitad el consumo de memoria respecto a `Float64List` ($8\text{ bytes/muestra}$).

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Arranque Perezoso):** `MainAppShell` no instancia `DjConsoleViewModel`, `ModularRackViewModel` ni `MediaVaultViewModel` hasta que el usuario accede a su módulo o comando.
- **REQ-02 (Instancia Única FFI):** `StudioCompositionRoot` comparte exactamente una instancia de `NativeAudioEngineFfi` y `NativeDspFfiBridge` con `DjDeckAudioService` y `TunnerOsKernel`.
- **REQ-03 (Telemetría Desacoplada):** La telemetría a 30 Hz se emite por `ValueNotifier` (`telemetryNotifier`, `playheadMsNotifier`) sin reconstruir el árbol raíz.
- **REQ-04 (Off-Main-Thread):** Decodificación WAV, parseo de `bravura_metadata.json`, exportación de stems/MIDI y persistencia de `MediaVault` se ejecutan en `Isolate.run` (con bandera inyectable `runInIsolate` para pruebas en `FakeAsync`, prohibiendo `FLUTTER_TEST` en `lib/`).
- **REQ-05 (Memoria Acotada):** `DjLiveMixRecorderEntity.appendChunk()` opera en $O(1)$ amortizado y los historiales/cachés mantienen cotas superiores documentadas.

### 3.2 Casos de Borde y Condiciones de Error
- Motores nativos no disponibles en entornos de prueba: degradación limpia mediante interfaces de dominio y banderas de inyección.
- Pestañas ocultas en `LazyIndexedStack`: el audio nativo continúa sin interrupciones mientras los timers de telemetría UI se suspenden.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `DjLiveMixRecorderEntity` mantiene buffer interno mutable con vista inmodificable externa.
- `ScoreUndoRedoHistory` acota `_undoStack` y `_redoStack`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- `NativeStudioAudioChannel` libera `_lastRawBytes` tras decodificación exitosa en modo nativo.
- `StudioAudioDeviceMatrixService` reutiliza buffers `Float32List` pre-asignados y aplica throttling al medidor VU.
- `hook/build.dart` compila `tunner_dsp` y `tunner_audio_engine` con `OptimizationLevel.o3`.

### 4.3 Capa de Presentación (Presentation Layer)
- `LazyIndexedStack` hidrata cada pestaña únicamente en su primera visita.
- `RepaintBoundary` aísla lienzos animados (`DjParallelWaveformPainter`, `MelodynePitchBlobPainter`, `_StrobePainter`, `TimelineArrangementPainter`, `_ClipWaveformPainter`).

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** $\le 10\text{ ms}$ entre captura acústica y actualización visual.
- **Consumo de CPU:** $0\text{ Hz}$ en timers de telemetría UI para pestañas ocultas.
- **Consumo de Memoria:** Reducción $\ge 45\%$ por activo PCM en `MediaVault` (`Float32List` vs `Float64List`) y complejidad $O(1)$ por chunk en grabación DJ.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] `test/core/performance/perf_budget_regression_suite_test.dart`
- [x] `test/core/architecture/import_graph/import_graph_architecture_test.dart`
- [x] `test/core/architecture/a2_us_0_1_no_flutter_test_in_lib_test.dart`

---

## 7. Referencias Técnicas y Bibliografía

1. `ADR-0283`: Presupuestos de Rendimiento, Hidratación Perezosa y Pipeline Zero-Jank.
2. `PLAN-PERF-OPT-2026-001`: Plan Integral de Rendimiento y Optimización de Tunner.
3. Documentación oficial de Dart `Isolate.run` y Flutter `RepaintBoundary`.
