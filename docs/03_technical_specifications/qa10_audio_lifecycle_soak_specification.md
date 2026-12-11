# QA-10 Audio Lifecycle Soak Specification

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-010`
- **Título Oficial:** Soak test de ciclo de vida para grabación multipista y análisis
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-11`
- **Última Modificación:** `2026-12-11`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Este documento define una prueba de larga duración para verificar el comportamiento de los componentes de práctica que mantienen estado durante sesiones prolongadas. La prueba mantiene una grabación activa, ingiere muestras acústicas, crea y alterna tomas de comparación y ejecuta análisis offline durante treinta minutos.

El test observa la cota del buffer de forma de onda, el crecimiento de memoria residente del proceso, la correspondencia entre inicios y paradas del servicio de grabación y la cancelación del timer al liberar el controlador. Se ejecuta de forma optativa y fuera de la suite estándar.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las fugas de memoria, timers pendientes y handles de audio suelen aparecer tras alternar repetidamente la captura, las tomas y el análisis, aunque las operaciones unitarias pasen. La suite corta no garantiza una ejecución continua del estado de grabación ni varios ciclos de selección de toma.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica una fórmula acústica nueva. El test alimenta muestras sintéticas reproducibles para aislar la retención de estado del controlador y del analizador de los permisos de micrófono o de variaciones del hardware.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El soak debe durar al menos 30 minutos en modo completo y no ejecutarse por defecto en CI estándar.
- **REQ-02:** Durante la grabación activa, debe registrar picos y muestras de tono de forma periódica, alternar tomas de comparación y analizar WAVs sintéticos repetidamente.
- **REQ-03:** La prueba verifica que la lista de picos crudos no excede el buffer compactado, que la vista de forma de onda se mantiene en 120 picos y que las selecciones permanecen dentro del conjunto de tomas.
- **REQ-04:** El número de inicios y paradas del servicio debe coincidir y la suscripción de amplitud debe cancelarse al terminar.
- **REQ-05:** Tras liberar el controlador, el timer no debe notificar nuevos cambios.
- **REQ-06:** El crecimiento observado de RSS al cierre no supera 128 MiB respecto a la muestra inicial. Este límite es un umbral de regresión del proceso de test, no un presupuesto de memoria de producción.
- **REQ-07:** Un modo smoke de dos segundos verifica el harness sin sustituir la duración requerida por el soak completo.

### 3.2 Casos de Borde y Condiciones de Error

- Error de decodificación de WAV o selección de toma inválida: la prueba falla con el ciclo que la originó.
- Grabación que queda activa al cerrar: falla la aserción de estado y la paridad start/stop.
- Exceso de buffer/RSS o callback tras `dispose()`: falla la validación.
- Las pruebas de hardware, consumo de batería y acceso real al micrófono no forman parte de este harness headless.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No cambia. Se ejercitan `PracticeTakeEntity` y `OfflinePracticeTakeAnalyzer` mediante datos sintéticos.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

El test usa un recorder in-memory con contadores de ciclo de vida y una suscripción de amplitud. No abre dispositivos ni archivos reales. La prueba registra periódicamente RSS mediante `ProcessInfo.currentRss`.

### 4.3 Capa de Presentación (Presentation Layer)

No se crea una UI ni se modifica el flujo de widgets. El `PracticeRecorderController` se opera directamente para evitar costos de rendering no relacionados con el objetivo.

## 5. Criterios de Rendimiento y Benchmarking

- **Duración completa:** mínimo 1800 s.
- **Cadencia de muestras:** 10 Hz durante la grabación activa.
- **Crecimiento máximo de RSS del proceso de test:** 128 MiB entre primera y última medición.
- **Memoria de waveform:** máximo 16384 picos crudos antes de compactación y 120 picos visibles.
- **Consumo de CPU:** la prueba espera entre iteraciones; no usa busy-wait.

## 6. Plan de Pruebas y Validación (QA)

- [x] Modo smoke opt-in de 2 s para verificar start/stop, alternancia de tomas y análisis (4 análisis y 3 alternancias aprobadas).
- [ ] Modo soak opt-in de 30 min; registrar duración y RSS final en ejecución dedicada.
- [x] Suite estándar omite la prueba si no se habilita `TUNNER_QA10_SOAK`.

Ejecución: `TUNNER_QA10_SOAK=1 flutter test --no-pub test/soak/qa10_audio_lifecycle_soak_test.dart`. Para validar solo el harness, `TUNNER_QA10_SOAK_SMOKE=1` ejecuta dos segundos. El soak completo no se ejecutó durante este cambio.

## 7. Referencias Técnicas y Bibliografía

1. Issue [#815 — QA-10](https://github.com/Nicolas11Leon/Tunner/issues/815).
2. `PracticeRecorderController` y `OfflinePracticeTakeAnalyzer`.
