# QA-04: Benchmark AOT comparativo en CI

## Metadatos

- **ID del Documento:** DOC-QA-2026-04
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

El benchmark AOT DSP-05 ya mide FFT Dart, procesamiento y entrega del worker C11, CPU y memoria en Linux/macOS, pero sus cifras solo aparecen en el log. QA-04 convierte esa medición en un reporte consultable por PR y compara base y head en el mismo runner para detectar cambios relevantes sin depender de un historial de máquinas distintas.

La comparación no mide latencia de audio real ni render de UI. RSS permanece como dato orientativo; el gate usa métricas p95 de las rutas del benchmark y CPU del proceso por ventana.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Una cifra absoluta de benchmark varía por host, carga compartida y sistema operativo. La primera comparación de CI mostró que un único p95 del worker C podía variar más de 2× incluso con el mismo código DSP. Base y head se miden cinco veces de forma alternada en el mismo runner y con el mismo ejecutable AOT; la mediana de esos p95 reduce el peso de una corrida atípica.

### 2.2 Fundamento de comparación

Para una métrica positiva `m`, el cambio relativo es `r = (m_head - m_base) / m_base`. Se marca regresión cuando el aumento excede tanto 20% como 10 µs para métricas temporales. La doble condición evita bloquear por fluctuaciones pequeñas o cercanas a la resolución de la medición. CPU usa las mismas unidades temporales. La memoria nativa exacta se reporta y cualquier incremento se señala, sin gate en esta iteración; RSS es ruidoso y no se compara como criterio de fallo.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** El benchmark conserva la salida humana y produce JSON versionado con host, modo, tamaño FFT, ventanas completadas/descartadas, percentiles, CPU y memoria.
- **REQ-02:** En PR, Linux y macOS ejecutan cinco rondas alternadas del benchmark sobre `base.sha` y `head.sha` en el mismo runner.
- **REQ-03:** La comparación cubre la mediana de p95 de FFT Dart, trabajo interno C, submit→snapshot y CPU de proceso por ventana.
- **REQ-04:** Una métrica temporal es regresión solo si el delta supera a la vez 20% y 10 µs; datos faltantes, no finitos, cero ventanas o pérdidas invalidan la medición y fallan el job.
- **REQ-05:** Un resumen Markdown aparece en Actions Step Summary y un artifact conserva JSON base/head y reporte.
- **REQ-06:** RSS se muestra como observación del host, nunca como gate.

### 3.2 Casos de Error

- Benchmark no compila, worker no carga, hay ventanas perdidas o el JSON no satisface el schema: job fallido con error explícito.
- Rutas de entrada/salida que resuelvan fuera del checkout: rechazadas para impedir path traversal desde argumentos de CI.
- Métrica base cero/no finita: comparación inválida y job fallido, sin división ambigua.
- Regresión bajo uno de los dos márgenes: se informa en tabla, pero no falla el gate.
- Regresión que supera ambos márgenes: resumen marcado y código de salida distinto de cero.

## 4. Diseño Técnico y Arquitectura

El job obtiene el código base en un subdirectorio separado, instala dependencias y compila el native DSP y el ejecutable AOT. Hace lo mismo para el checkout del PR y alterna cinco ejecuciones base/head, cambiando qué revisión inicia cada ronda. El benchmark escribe JSON por ronda; el comparador Python valida esquema, calcula la mediana de los p95 y publica el resumen Markdown y los datos crudos.

No cambia el dominio, infraestructura de audio, FFI ni UI. El benchmark sigue siendo una herramienta offline de CI.

## 5. Criterios de Rendimiento y Benchmarking

- 300 ventanas sintéticas, FFT de 4096 muestras a 44.1 kHz, idénticas para base/head.
- Percentiles p50/p95/p99 y máximos preservados para diagnóstico; el gate compara la mediana de cinco p95 por revisión.
- Comparación dentro de cada OS, sin comparar Linux con macOS.
- CPU por ventana y bytes nativos reportados; RSS informativo.

## 6. Plan de Pruebas y Validación

- Pruebas del comparador para baseline igual, outlier aislado, fluctuación debajo del margen, regresión sostenida que supera ambos márgenes, rondas incompletas, JSON inválido, pérdida de ventanas y valores no finitos.
- Ejecución local del benchmark y revisión de JSON/reporte.
- CI remota completa en PR con ambos hosts.

## 7. Referencias

- [Benchmark DSP-05](../../tool/bench_dsp05_native_spectrum_worker.dart)
- [ADR-0324](../04_adrs/0324_qa04_paired_benchmark_regressions.md)
- [UC-813](../02_use_cases/813_uc_qa04_paired_benchmarks.md)
