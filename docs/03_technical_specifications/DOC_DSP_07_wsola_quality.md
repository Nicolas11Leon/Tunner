# DOC-DSP-07-2026-001: Calidad y límites del time-stretch WSOLA

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-28
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Tunner engineering

## 1. Resumen Ejecutivo

El motor C11 de Tunner procesa tempo con WSOLA persistente por pista y Key Lock. La cobertura previa solo caracterizaba un tono mono en 1.25x y 0.80x. La caracterización añadió tonos compuestos, ataques, estéreo y estado incremental; detectó y corrigió una pérdida de transientes y una desviación de tono en L/R.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Estado actual

`TunnerWsolaStretcher` usa ventana Hann de 1024 muestras, salto de síntesis de 512 muestras y tolerancia de búsqueda de ±256 muestras. El avance de análisis es `hop * tempo_ratio`; la duración esperada es aproximadamente `N / tempo_ratio`, con desviación por cola, retardo y bloques incompletos. La línea base calculaba correlación solo con L: para L=440 Hz/R=660 Hz a 1.15x, R salió a 696.83 Hz. La búsqueda ahora compara L/R de forma conjunta. También detecta ataques dentro del avance de análisis y ajusta la posición candidata para ubicarlos en el tiempo de salida nominal, limitada por la tolerancia ya existente.

### 2.2 Métricas

- Desviación de pitch: `cents = 1200 * log2(f_out / f_ref)` en regiones estacionarias.
- Error de duración: `abs(N_out - N_in / r)`; excluir latencia fija de ventana y cola al definir tolerancia.
- Discontinuidad: máximo de `abs(y[n] - y[n-1])` y medición localizada en límites de hop frente a un control sin cambio.
- Preservación de transientes: error de posición y amplitud de picos de impulso, comparados con el mapeo temporal `t_out ≈ t_in / r`.
- Balance estéreo: diferencia en dB entre energías L/R en regiones coincidentes, contrastada con la referencia de entrada.
- Tiempo real: duración máxima y percentiles del procesamiento por bloque frente al presupuesto `frames / sample_rate`; indicar CPU, compilador, build y tracks activos.
- Detección de ataque: para cada muestra de análisis se evalúa `u[n] = (ΔL[n])² + (ΔR[n])²`. Se clasifica ataque si `max(u) > 6² * mean(u)` en el tramo analizado. El umbral peak/RMS de 6 equivale a 15.6 dB y excede la relación cercana a √2 de una señal sinusoidal estacionaria; su propósito es evitar que tonos periódicos activen el anclaje.
- Alineación de ataque: para ratio `r`, posición de análisis nominal `a` y ataque `t`, el offset nominal dentro del hop de salida es `d = (t-a)/r`; se elige `s = t-d` y se limita `s-a` a ±256 muestras. Así no se amplía la ventana de búsqueda ni el lookahead del callback.

Las tolerancias no se fijan antes de ejecutar la línea base: se derivarán del retardo fijo del procesador, los controles de referencia y la variación entre ejecuciones. No se afirmará calidad perceptual a partir de un solo seno o de una métrica de muestras.

## 3. Especificación Funcional

### 3.1 Requerimientos verificables

- **REQ-01:** admitir `tempo_ratio` `[0.25, 4.0]`, acotando valores no finitos. El tempo de la consola sigue en `[0.5, 2.0]`; los extremos solo se dan al combinarlo con la tonalidad (ADR 0365). Fuera de `[0.5, 2.0]` la calidad no está caracterizada.
- **REQ-02:** preservar el tono en señales estacionarias y la duración aproximada en ratios 0.5, 0.85, 1.15 y 2.0.
- **REQ-03:** seleccionar coincidencias WSOLA con correlación normalizada conjunta de ambos canales y preservar sus tonos relativos; la prueba estéreo mide ambos canales dentro de ±10 Hz y balance RMS L/R con tolerancia ±0.15.
- **REQ-04:** conservar estado entre llamadas parciales y permitir cambios de ratio sin reiniciar buffers.
- **REQ-05:** la ruta en tiempo real no asigna memoria, bloquea ni espera activamente.
- **REQ-06:** preservar energía y posición de impulsos sintéticos a ±256 muestras de `t/r` para ratios 0.5, 0.85, 1.15 y 2.0; la prueba determinista verifica cuatro ataques por ratio.

### 3.2 Bordes y errores

Cubrir entrada vacía, silencio, energía casi nula, punteros opcionales según contrato, señal parcial, EOF con relleno de cola, NaN/Inf y cambios de ratio entre bloques. La prueba de EOF debe distinguir silencio de cola del contenido real.

## 4. Diseño Técnico

### 4.1 Capa de dominio

No se añaden entidades Dart: el contrato de tempo y pitch pertenece al procesador de infraestructura ya definido.

### 4.2 Infraestructura

Evaluar y, si las métricas lo justifican, ajustar `native/engine/tunner_wsola.c`. El estado continúa preasignado por pista y el procesamiento permanece dentro del worker nativo existente. El motor de efectos se organiza en unidades C por responsabilidad: `tunner_dj_fx.c` (rampas/filtros/retardo), `tunner_resampler.c`, `tunner_wsola.c`, `tunner_freeverb.c` y `tunner_convolver.c`; `tunner_dj_fx_internal.h` concentra utilidades privadas compartidas. No introducir cálculo pesado en UI ni nuevas asignaciones por bloque.

En las pistas, WSOLA es la primera etapa de la cadena de tempo y tono (`tunner_audio_engine_time_pitch.c`, ADR 0365) y el remuestreador la segunda. `tunner_wsola_input_needed` dice cuántas muestras faltan. Cada trama posterior a la primera exige `max(1024 + 256, avance)` muestras desde su posición nominal, para que la búsqueda de transitorios no dependa de cuántas haya en el búfer.

Un bloque del motor con la cadena completa a tempo 1,05 cuesta 470 ns por muestra con bloqueo y 483 sin él. A tempo 1, sin la cadena, cuesta 164. El detalle y las condiciones de la medida están en DOC-A2-US-4.8, sección 4.3.

### 4.3 Presentación

Sin cambios de UI. La consola mantiene sus controles actuales de tempo y Key Lock.

## 5. Rendimiento y Benchmarking

`native/engine/wsola_block_bench.c` mide `tunner_engine_render_block_planar`, incluido source pull de buffers residentes, WSOLA por pista, mezcla, buses, master y limitador. No incluye decodificación de archivos ni planificación/latencia del dispositivo. En el host registrado en el spike, ocho pistas a 128 frames tuvieron p99 máximo 0.271 ms (presupuesto 2.667 ms); ocho pistas a 512 frames tuvieron p99 máximo 0.611 ms (presupuesto 10.667 ms). Informar p50/p95/p99/máximo con hardware y compilador identificados; estos valores no son un presupuesto universal.

## 6. Plan de Pruebas y Validación

- [x] Corpus mono/estéreo determinista de tonos compuestos, transientes y silencio.
- [x] Ratios 0.5, 0.85, 1.15 y 2.0; bloques completos/parciales, EOF y cambio de ratio.
- [x] Pitch por cruces por cero en ventanas estacionarias; tolerancia ±10 Hz en el corpus de tonos.
- [x] Build CMake Release, benchmark del grafo, prueba Flutter dirigida y `flutter analyze --no-pub`.
- [ ] CI remota con builds Android y Sonar.

## 7. Referencias

1. Verhelst, W. y Roelands, M. “An Overlap-Add Technique Based on Waveform Similarity (WSOLA) for High Quality Time-Scale Modification of Speech”, ICASSP 1993.
2. `native/engine/tunner_wsola.c`, implementación WSOLA.
3. `docs/02_use_cases/226_uc_effects_and_dj_audio_graph.md`, UC-226.
4. Grofit, S. y Lavner, Y. “Time-Scale Modification of Audio Signals Using Enhanced WSOLA With Management of Transients”, IEEE Transactions on Audio, Speech, and Language Processing, 16(1), 2008. https://doi.org/10.1109/TASL.2007.909444.
5. Driedger, J. y Müller, M. “A Review of Time-Scale Modification of Music Signals”, Applied Sciences 6(2), 2016. https://doi.org/10.3390/app6020057.
