# DOC-DSP-2026-647: Remuestreador polifásico de clips

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen Ejecutivo

La ruta de clips del motor C11 avanza el cabezal fraccional y mezcla dos muestras vecinas con interpolación lineal. Eso no aplica un filtro antialias al reducir la frecuencia efectiva. El sinc existente pertenece al código de efectos por lotes: usa una historia circular, evalúa seno/coseno por salida y la API mono auxiliar reserva memoria. No es apto para el callback de clips.

Esta especificación limita el cambio al lector PCM del callback. Una tabla polifásica windowed-sinc, precomputada al crear el motor, permitirá filtrar cada muestra con kernels SSE2/NEON o escalar, sin asignaciones, locks ni trigonometría durante el procesamiento.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

En `tunner_audio_engine_dsp.c`, el paso de lectura es `step = source_sample_rate / engine_sample_rate * rate`; la muestra actual interpola linealmente `floor(pos)` y la siguiente. Cuando `step > 1`, la salida reduce la frecuencia y necesita limitar la banda de entrada antes de decimar. La mezcla lineal no satisface esa condición. Cuando `step < 1`, el sinc reconstruye mejor contenido de alta frecuencia que la interpolación lineal.

### 2.2 Fundamento Teórico

Para una posición fraccional `p`, cada tap `k` usa `h[k] = c * sinc(c * (k - p)) * w(k - p)`, donde `sinc(x)=sin(πx)/(πx)` y `c=0.90 * min(1,1/step)`. El margen 0.90 reserva una banda de transición para el FIR finito; `step` es la razón entre frecuencia fuente y salida, multiplicada por playback rate. Se normalizan los coeficientes por fase para que la ganancia DC sea uno. Una ventana Blackman-Harris de 4 términos reduce lóbulos laterales; el soporte simétrico es de 28 taps, elegido al medir que 16 taps incumplen banda pasante/rechazo y 24 taps no alcanzan 60 dB de rechazo. La prueba espectral protege ese mínimo.

El factor `c` se cuantiza en 24 valores logarítmicos para pasos efectivos entre 0.25 y 16.0. El máximo cubre una conversión fuente/salida 4:1 combinada con playback rate 4x; el mínimo paso resulta del límite de rate 0.25 con sample rates iguales. La fase se trunca a una de 256 posiciones por muestra (`floor(frac * 256)`), por lo que su error es menor que 1/256 de muestra; la tabla ocupa 672 KiB por motor.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** reproducir cada clip a la posición fraccional indicada por la frecuencia fuente, la frecuencia del motor y el control de velocidad.
- **REQ-02:** limitar la banda de entrada cuando `step > 1` para evitar alias audible.
- **REQ-03:** no asignar memoria, adquirir locks ni ejecutar seno/coseno/logaritmos en el callback.
- **REQ-04:** mantener salida finita, ganancia DC unitaria y equivalencia SIMD/escalar dentro de la tolerancia indicada por el plan.
- **REQ-05:** conservar la semántica de loop, fin de clip, seek, mute, pause, fade y rate actual.
- **REQ-06:** soportar mono y stereo, cualquier longitud válida de clip y bordes sin leer fuera del buffer.

### 3.2 Casos de Borde y Condiciones de Error

- En modo loop, los taps envuelven módulo el número de frames, incluso para clips cortos.
- Sin loop, los taps fuera del clip repiten la muestra de borde (extensión constante), evitando acceso fuera de límites.
- Paso no finito se sanitiza; el control válido existente limita el paso entre 0.25 y 4.0.
- Tabla no disponible: el motor conserva el fallback lineal seguro y el estado de inicialización informa el fallo; creación y destrucción de tabla nunca ocurren en el callback.
- La última posición no-loop mantiene la política actual de terminar al cruzar `frame_count`.

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio

Sin cambios: el remuestreo es detalle de infraestructura nativa.

### 4.2 Capa de Infraestructura / Datos

Un módulo privado `tunner_audio_engine_resampler` prepara la tabla al crear el motor y la libera al destruirlo. El renderizador calcula el factor de cutoff y el índice de fase, reúne hasta 28 muestras contiguas por canal, y acumula productos vectoriales. SSE2 y NEON son condicionales de compilador; el mismo módulo conserva el kernel escalar. Los buffers y la tabla son propiedad exclusiva del motor; el callback no cambia ABI.

### 4.3 Capa de Presentación

Sin cambios. El motor entrega el mismo flujo PCM al mezclador existente.

## 5. Criterios de Rendimiento y Benchmarking

- Memoria de tabla máxima: 672 KiB por motor.
- Sin asignación ni bloqueo por muestra ni por bloque.
- Mantener el tiempo de callback por debajo del presupuesto de bloque para el número máximo actual de slots de clips.
- Registrar baseline y resultado del kernel en `docs/spikes/009_dsp01_polyphase_resampler.md` con compilador, arquitectura y tamaño de bloque.

## 6. Plan de Pruebas y Validación

- Impulso y seno DC/1 kHz/10 kHz para respuesta, normalización y bordes.
- Tono por encima de Nyquist de salida (30 kHz a 96→44.1 kHz) para rechazo de alias.
- Reproducir pasos 0.25, 0.5, 1, 2 y 4, clip corto, loops, mono y estéreo.
- Comparar kernel SIMD con escalar y ejecutar la prueba de guardia de tiempo real del engine.

## 7. Referencias Técnicas

1. Smith, Julius O. *Digital Audio Resampling Home Page*, CCRMA, Stanford University.
2. Harris, Fredric J. “On the Use of Windows for Harmonic Analysis with the Discrete Fourier Transform”, *Proceedings of the IEEE*, 1978.
