# Spike 010: Caracterización de calidad WSOLA

- **Estado:** En progreso
- **Fecha:** 2026-12-13
- **Issue:** [DSP-07 / #651](https://github.com/Nicolas11Leon/Tunner/issues/651)
- **Plan:** [PLAN-DSP-07-2026-001](../05_implementation_plans/PLAN_DSP_07_wsola_quality.md)

## Pregunta

¿El WSOLA nativo actual mantiene pitch, transientes y coherencia estéreo entre 0.5x y 2.0x bajo llamadas incrementales de tiempo real?

## Inspección inicial

- Ventana Hann: 1024 muestras; salto de síntesis: 512; búsqueda: ±256.
- Estado de entrada/salida y solapamiento viven en `TunnerWsolaStretcher`; la estructura se crea fuera del procesamiento por pista.
- La búsqueda normalizada inicial usaba cada cuarta muestra para exploración gruesa y todas para refinar; ambas leían solo el canal izquierdo.
- La síntesis aplica la misma posición seleccionada a L/R y usa `memmove`/buffers preasignados.
- Prueba existente: seno mono 440 Hz, 1.25x/0.80x, tolerancia de duración 1024 frames, frecuencia ±10 Hz y salto máximo 0.15. No cubre el rango completo ni transientes/estéreo.

## Protocolo reproducible

Crear entradas sintéticas con semilla fija: senos, acordes no coincidentes entre canales, impulsos y ruido determinista. Ejecutar los cuatro ratios en una llamada de conveniencia y en bloques persistentes de 128/256/512 frames; cambiar el ratio en mitad de secuencia. Registrar frecuencia en cents, longitud, salto por hop, posición/amplitud de transientes, energía L/R y duración de procesamiento para 1/4/8 pistas.

## Resultados

- **Antes de la corrección:** prueba de grafo con seno L=440 Hz y R=660 Hz, ratio 1.15, 48 kHz/256 frames. El canal R se midió en 696.83 Hz (error +36.83 Hz, aproximadamente +94 cents), mientras L mantenía su tono. La causa corresponde al selector de candidatos basado solo en L.
- **Corrección evaluada:** guardar referencia también del canal R y usar correlación normalizada conjunta L/R para elegir el desplazamiento de análisis. Esto preserva imagen estéreo y no cambia API ni agrega asignaciones en el callback.
- **Después de la corrección:** prueba de grafo exige L=440 ±10 Hz y R=660 ±10 Hz en 0.5x, 0.85x, 1.15x y 2.0x, con 64 bloques de 256 frames por ratio y ambos canales finitos/no silenciosos. El conjunto `a2_us_4_8_dj_effects_graph_test.dart` pasa e incluye también los cuatro ratios en prueba mono.
- **Microbenchmark reproducible:** `native/engine/wsola_block_bench.c` llama a 1/4/8 stretchers persistentes, con 128/256/512 frames, ratios 0.5/0.85/1.15/2.0 y entradas pseudoaleatorias estéreo deterministas. Comandos: `cmake -S native/engine -B /tmp/tunner-wsola-build -DCMAKE_BUILD_TYPE=Release`; `cmake --build /tmp/tunner-wsola-build --parallel 2`; compilar el harness con `cc -O3 -std=c11 -I native/engine native/engine/wsola_block_bench.c -L/tmp/tunner-wsola-build -Wl,-rpath,/tmp/tunner-wsola-build -ltunner_audio_engine -lm -o /tmp/wsola_block_bench`; ejecutar `/tmp/wsola_block_bench`.
- **Entorno y resultado:** Linux 7.0.0-44-generic x86_64, Intel Core i5-10300H, GCC 13.3, Release. Ocho pistas/128 frames (presupuesto 2.667 ms), p99/máximo por ratio: 0.50x 0.546/0.647 ms; 0.85x 0.435/0.495 ms; 1.15x 0.546/0.584 ms; 2.0x 0.365/0.602 ms. Ocho pistas/512 frames a 2.0x: 0.440/0.666 ms frente a 10.667 ms de presupuesto. El máximo agregado queda bajo el presupuesto en esta máquina.
- **Límite de la medición:** microbenchmark aislado de WSOLA; no incluye decode/source pull, mezcla, otros efectos ni callbacks de sistema. Los percentiles son sensibles a carga del host y no equivalen a una prueba en dispositivo real.
- **Hallazgo de transientes:** una prueba exploratoria con seno de 440 Hz más impulsos de amplitud 0.9 a frames 6000, 12000, 18000, 24000, 30000 y 36000 perdió el primer impulso a ratio 2.0. Para el frame 6000 (posición de salida esperada 3000), la ventana ±1024 alrededor del punto esperado solo alcanzó el fondo senoidal (~0.08). El caso se mantiene documentado como fallo de caracterización, no como test verde; evidencia un defecto que necesita solución transitoria antes de cerrar #651.
- **Cobertura aún abierta:** definir y corregir preservación temporal de transientes, cambio de ratio sostenido en un track real y medición end-to-end del callback. No se afirma aún que #651 esté completo.

## Referencias

1. Verhelst, W. y Roelands, M. “An Overlap-Add Technique Based on Waveform Similarity (WSOLA) for High Quality Time-Scale Modification of Speech”, ICASSP 1993. [PDF](https://sps.ewi.tudelft.nl/Education/courses/ee4c03/assignments/audio_lpc/roelands93icassp.pdf).
2. Grofit, S. y Lavner, Y. “Time-Scale Modification of Audio Signals Using Enhanced WSOLA With Management of Transients”, IEEE Transactions on Audio, Speech, and Language Processing, 16(1), 2008. [DOI](https://doi.org/10.1109/TASL.2007.909444).
3. Driedger, J. y Müller, M. “A Review of Time-Scale Modification of Music Signals”, Applied Sciences 6(2), 2016. [Artículo](https://www.mdpi.com/2076-3417/6/2/57).

La literatura reconoce limitaciones del WSOLA estándar en transientes musicales y propone detección y tratamiento específico de esas regiones; por eso el fallo observado requiere diseño de transientes, no solo ampliar la tolerancia de correlación.

## Criterio de salida

Cada métrica debe incluir señal, ratio, tamaño de bloque, sample rate, tolerancia, plataforma, compilador y comandos exactos. La regresión estéreo ya confirma un defecto y una corrección; cerrar el issue requiere cubrir los casos pendientes y medir el presupuesto de callback.
