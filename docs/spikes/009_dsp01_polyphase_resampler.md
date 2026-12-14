# Spike 009: Costo y respuesta del remuestreo DSP-01

- **Estado:** Medición local y CI completados
- **Fecha:** 2026-12-13
- **Objetivo:** comparar el lector lineal actual con el kernel polifásico en coste por bloque, respuesta en banda pasante y rechazo de alias antes de adoptarlo en producción.
- **Plataforma inicial:** Linux x86_64, Intel Core i5-10300H @ 2.50 GHz, GCC 13.3.0, C11, `-O1` como la guardia RT; CMake `-O3` compiló el target.
- **Baseline lineal:** 2.13 μs por bloque estéreo de 128 frames con 4 clips y 20.07 μs con 32 clips.
- **Kernel SSE2:** 87.00 μs por bloque con 4 clips y 700.39 μs con 32 clips.
- **Fallback escalar:** 100.61 μs por bloque con 4 clips y 774.71 μs con 32 clips.
- **Paridad numérica:** máximo absoluto SSE2/escalar `3.0e-7` en pasos 0.25, 0.5, 1, 2, 4, 8.71 y 16.
- **Respuesta medida 96→44.1 kHz:** 10 kHz = −0.073 dB; alias de 30 kHz a 14.1 kHz = −71.28 dB; con playback 4x, alias acelerado = −188.77 dB. Las mediciones de diseño descartaron 16 taps (−27.63 dB, −0.800 dB a 10 kHz) y 24 taps (−50.34 dB, −0.168 dB).
- **Criterio:** ≥60 dB de rechazo para tono de 30 kHz; error ≤0.2 dB a 10 kHz; kernel SIMD por debajo de 50% del periodo de bloque con 4 clips y por debajo del periodo de bloque con 32 clips.
- **Resultado:** 28 taps y 24 bandas de cutoff cumplen los límites acústicos. El kernel SSE2 ocupa 3.00% del periodo de bloque a 44.1 kHz/128 frames con 4 clips y 24.13% con 32 clips; el escalar ocupa 3.47% y 26.69%. El guard de callback renderiza un clip activo mientras rastrea asignaciones y locks: cero llamadas prohibidas. Las conversiones de banda pasante 44.1→48 y 48→96 kHz pasan; el test nativo y el build CMake pasan localmente.
- **CI:** GitHub Actions #1087 (`49133388510`) completó todos los jobs en verde en commit `cdf737b2cb35e255711763b8ff0284b40bef2afb`, incluyendo Native Assets, Android, Linux, MCP AOT, integración, cuatro shards y Flutter analyze/test/coverage. El primer CI encontró la omisión del nuevo `.c` en `hook/build.dart`; se corrigió y el reintento verificó el árbol completo.
