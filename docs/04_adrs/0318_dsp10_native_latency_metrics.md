# ADR-0318: Informar periodo de búfer estimado con fuente C11 explícita

- **Estado:** Aceptado
- **Fecha:** 2026-12-14
- **Decisores:** Tunner Core Team
- **Relacionado:** DSP-10 (#656), [especificación](../03_technical_specifications/dsp10_native_latency_metrics.md), [UC-293](../02_use_cases/293_uc_dsp10_native_latency_metrics.md)

## Contexto

La UI ya deriva `bufferSize / sampleRate` de la matriz deseada y lo muestra como latencia. Esto representa un periodo teórico de callback, no una observación C11 ni una medida de latencia total. El backend puede informar tasa y periodo interno de playback después de inicializar el dispositivo, pero esos valores tampoco incluyen el recorrido completo de hardware.

## Decisión

Exponer un snapshot nativo de intento único con la configuración C11 y los datos playback que miniaudio reporta cuando están disponibles. Mantenerlos en un DTO puro y presentar el tiempo de un periodo como “periodo estimado de búfer”, con fuente explícita. La lectura usa una secuencia atómica y no bloquea ni añade trabajo al callback. No estimar round-trip ni latencia acústica total.

## Consecuencias

- El músico ve los valores activos del motor y una estimación calculada con unidades coherentes.
- Las diferencias entre configuración C11 y el periodo interno del backend son visibles.
- Algunos backends no informan tasa/periodo interno; la UI debe mostrar el fallback configurado o “no disponible”.
- Se corrige una etiqueta previa demasiado amplia sin prometer una precisión que la aplicación no mide.
- La captura loopback y la medición física continúan fuera del alcance.
