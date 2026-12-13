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
- **Después de la corrección:** prueba de grafo exige L=440 ±10 Hz y R=660 ±10 Hz en 0.5x, 0.85x, 1.15x y 2.0x, con 64 bloques de 256 frames por ratio; balance RMS L/R dentro de ±0.15. La prueba de impulsos valida cuatro ataques por ratio, energía superior a 0.3 y posición dentro de ±256 muestras de `t/r`. El conjunto también valida el cambio de ratio 0.85x→1.15x, fuente parcial, EOF, silencio y estado persistente.
- **Detector de ataques:** por cada vector de derivada estéreo `u[n]=(ΔL[n])²+(ΔR[n])²`, clasificar ataque si `max(u)>36*mean(u)` (peak/RMS >6, 15.6 dB). Elegir posición candidata `s=t-(t-a)/r`, acotando `s-a` a ±256 frames. El lookahead existente no cambia y el detector no asigna memoria.
- **Microbenchmark reproducible:** `native/engine/wsola_block_bench.c` llama a `tunner_engine_render_block_planar`, con 1/4/8 pistas, 128/256/512 frames, ratios 0.5/0.85/1.15/2.0 y buffers deterministas. Incluye pull de fuente residente, WSOLA por pista, mezcla, buses, master y limitador. Comandos: `cmake -S native/engine -B /tmp/tunner-wsola-build -DCMAKE_BUILD_TYPE=Release`; `cmake --build /tmp/tunner-wsola-build --parallel 2`; compilar con `cc -O3 -std=c11 -I native/engine native/engine/wsola_block_bench.c -L/tmp/tunner-wsola-build -Wl,-rpath,/tmp/tunner-wsola-build -ltunner_audio_engine -lm -o /tmp/wsola_block_bench`; ejecutar `/tmp/wsola_block_bench`.
- **Entorno y resultado:** Linux 7.0.0-44-generic x86_64, Intel Core i5-10300H, GCC 13.3, Release. Presupuestos a 48 kHz: 128 frames=2.667 ms, 256=5.333 ms, 512=10.667 ms. El peor p99/máximo entre ratios fue: 1 pista, 0.084/0.134 ms (128), 0.113/0.353 ms (256), 0.173/0.408 ms (512); 4 pistas, 0.245/0.351 ms, 0.457/0.735 ms, 0.493/0.817 ms; 8 pistas, 0.272/0.350 ms, 0.389/0.598 ms, 0.681/1.106 ms. Los tres tamaños permanecen bajo su presupuesto en este host.
- **Límite de la medición:** el harness mide el grafo pull C11 sin dispositivo/driver, decoder de archivos ni scheduling OS; la carga del host afecta los máximos. No equivale a una prueba en hardware de audio.
- **Resultado transitorio:** el caso que antes perdía el impulso de frame 6000 a 2.0x ahora supera el test. La regresión verifica cuatro impulsos en los cuatro ratios y detecta tanto energía recuperada como alineación nominal.
- **Cobertura aún abierta:** CI remota (Android/Sonar) y escucha/corpus de música grabada; los tests actuales son deterministas sintéticos. La implementación, los límites y el test local quedan completos, pero no se declara cerrado #651 hasta que CI remota confirme.

## Referencias

1. Verhelst, W. y Roelands, M. “An Overlap-Add Technique Based on Waveform Similarity (WSOLA) for High Quality Time-Scale Modification of Speech”, ICASSP 1993. [PDF](https://sps.ewi.tudelft.nl/Education/courses/ee4c03/assignments/audio_lpc/roelands93icassp.pdf).
2. Grofit, S. y Lavner, Y. “Time-Scale Modification of Audio Signals Using Enhanced WSOLA With Management of Transients”, IEEE Transactions on Audio, Speech, and Language Processing, 16(1), 2008. [DOI](https://doi.org/10.1109/TASL.2007.909444).
3. Driedger, J. y Müller, M. “A Review of Time-Scale Modification of Music Signals”, Applied Sciences 6(2), 2016. [Artículo](https://www.mdpi.com/2076-3417/6/2/57).

La literatura reconoce limitaciones del WSOLA estándar en transientes musicales y propone detección y tratamiento específico de esas regiones. La regresión observada motivó el detector y anclaje de ataques medidos arriba; el corpus sintético no permite inferir todavía calidad perceptual en grabaciones.

## Criterio de salida

Cada métrica debe incluir señal, ratio, tamaño de bloque, sample rate, tolerancia, plataforma, compilador y comandos exactos. La caracterización sintética, el estado incremental y el render del grafo están cubiertos localmente. DSP-07 queda pendiente de CI remota para el commit actualizado y de escucha/corpus de música grabada antes de declarar calidad perceptual.
