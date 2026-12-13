# DOC-DSP-07-2026-001: Calidad y límites del time-stretch WSOLA

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Tunner engineering

## 1. Resumen Ejecutivo

El motor C11 de Tunner ya procesa tempo con WSOLA persistente por pista y preservación de tono cuando Key Lock está activo. La cobertura previa solo caracterizaba un tono mono en 1.25x y 0.80x. Esta especificación define una evaluación reproducible de extremos de tempo, transientes, señales polifónicas, estéreo y procesamiento por bloques, antes de modificar el algoritmo.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Estado actual

`TunnerWsolaStretcher` usa ventana Hann de 1024 muestras, salto de síntesis de 512 muestras y tolerancia de búsqueda de ±256 muestras. El avance de análisis es `hop * tempo_ratio`; por tanto, para entrada de duración `N`, la duración esperada es aproximadamente `N / tempo_ratio`, con desviación acotada por latencia/cola y bloques incompletos. La línea base calculaba la correlación de búsqueda solo con L: para L=440 Hz/R=660 Hz a 1.15x, R salió a 696.83 Hz. El selector ahora puntúa ambas referencias estéreo conjuntamente y la regresión comprueba ambos pitches con ±10 Hz a los cuatro ratios en bloques de 256 frames.

### 2.2 Métricas

- Desviación de pitch: `cents = 1200 * log2(f_out / f_ref)` en regiones estacionarias.
- Error de duración: `abs(N_out - N_in / r)`; excluir latencia fija de ventana y cola al definir tolerancia.
- Discontinuidad: máximo de `abs(y[n] - y[n-1])` y medición localizada en límites de hop frente a un control sin cambio.
- Preservación de transientes: error de posición y amplitud de picos de impulso, comparados con el mapeo temporal `t_out ≈ t_in / r`.
- Balance estéreo: diferencia en dB entre energías L/R en regiones coincidentes, contrastada con la referencia de entrada.
- Tiempo real: duración máxima y percentiles del procesamiento por bloque frente al presupuesto `frames / sample_rate`; indicar CPU, compilador, build y tracks activos.

Las tolerancias no se fijan antes de ejecutar la línea base: se derivarán del retardo fijo del procesador, los controles de referencia y la variación entre ejecuciones. No se afirmará calidad perceptual a partir de un solo seno o de una métrica de muestras.

## 3. Especificación Funcional

### 3.1 Requerimientos verificables

- **REQ-01:** mantener soporte de `tempo_ratio` `[0.5, 2.0]`, acotando valores no finitos según el contrato existente.
- **REQ-02:** preservar el tono en señales estacionarias y la duración aproximada en ratios 0.5, 0.85, 1.15 y 2.0.
- **REQ-03:** seleccionar coincidencias WSOLA con correlación normalizada conjunta de ambos canales y preservar sus tonos relativos; la prueba estéreo mide ambos canales dentro de ±10 Hz en tonos estables.
- **REQ-04:** conservar estado entre llamadas parciales y permitir cambios de ratio sin reiniciar buffers.
- **REQ-05:** la ruta en tiempo real no asigna memoria, bloquea ni espera activamente.
- **REQ-06:** preservar posición y energía de transientes dentro de una tolerancia musical definida por corpus; un caso a 2.0x pierde actualmente el impulso de entrada a frame 6000 y mantiene DSP-07 abierto hasta corregirlo.

### 3.2 Bordes y errores

Cubrir entrada vacía, silencio, energía casi nula, punteros opcionales según contrato, señal parcial, EOF con relleno de cola, NaN/Inf y cambios de ratio entre bloques. La prueba de EOF debe distinguir silencio de cola del contenido real.

## 4. Diseño Técnico

### 4.1 Capa de dominio

No se añaden entidades Dart: el contrato de tempo y pitch pertenece al procesador de infraestructura ya definido.

### 4.2 Infraestructura

Evaluar y, si las métricas lo justifican, ajustar `native/engine/tunner_dj_fx.c`. El estado continúa preasignado por pista y el procesamiento permanece dentro del worker nativo existente. No introducir cálculo pesado en UI ni nuevas asignaciones por bloque.

### 4.3 Presentación

Sin cambios de UI. La consola mantiene sus controles actuales de tempo y Key Lock.

## 5. Rendimiento y Benchmarking

Registrar coste de bloque para 1, 4 y 8 pistas, sample rate y tamaño de bloque. `native/engine/wsola_block_bench.c` mide el tramo WSOLA aislado; la medición integral debe además incluir decode/source pull, mezcla y efectos para completar el callback dentro de su presupuesto temporal. Informar p50/p95/p99/máximo con hardware y compilador identificados. No declarar un porcentaje de CPU universal sin fijar la máquina de referencia.

## 6. Plan de Pruebas y Validación

- [ ] Corpus mono/estéreo determinista de seno, acordes, transientes y silencio.
- [ ] Ratios 0.5, 0.85, 1.15 y 2.0; bloques completos/parciales y cambios de ratio.
- [ ] Pitch por autocorrelación o estimador espectral validado; medir en ventanas sin transiente.
- [ ] Builds nativos, prueba Flutter y CI completa con Sonar.

## 7. Referencias

1. Verhelst, W. y Roelands, M. “An Overlap-Add Technique Based on Waveform Similarity (WSOLA) for High Quality Time-Scale Modification of Speech”, ICASSP 1993.
2. `native/engine/tunner_dj_fx.c`, implementación WSOLA.
3. `docs/02_use_cases/226_uc_effects_and_dj_audio_graph.md`, UC-226.
4. Grofit, S. y Lavner, Y. “Time-Scale Modification of Audio Signals Using Enhanced WSOLA With Management of Transients”, IEEE Transactions on Audio, Speech, and Language Processing, 16(1), 2008. https://doi.org/10.1109/TASL.2007.909444.
5. Driedger, J. y Müller, M. “A Review of Time-Scale Modification of Music Signals”, Applied Sciences 6(2), 2016. https://doi.org/10.3390/app6020057.
