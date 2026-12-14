# ADR-0310: Worker nativo para DSP-05
- **Estado:** Aceptado
- **Fecha:** 2026-12-13
- **Contexto:** DSP-05 pide FFT C11 y lectura Dart lock-free; el repositorio ya ejecuta FFT, croma, acordes y armónicos en isolate Dart. Se debe concretar el incremento sin duplicar función ni mover trabajo al callback.
- **Decisión:** Se implementa como backend experimental opt-in: hilo C11 separado, ring acotado de ventanas, buffers preasignados y snapshots con slots versionados/lectura sin espera. El worker Dart permanece como referencia y fallback; C no se activa por defecto. El benchmark Linux mide un costo por ventana mayor en C que en Dart, así que no hay evidencia para cambiar el valor predeterminado.
- **Consecuencias:** Preserva callback/UI y la exactitud temporal del backend estable; evita que snapshots atrasados cambien el análisis actual. El modo de evaluación puede elevar CPU al calcular en paralelo y no se recomienda en producción. Agrega lifecycle, ABI y soporte nativo condicional. El valor predeterminado solo puede cambiar después de mejora reproducible, CI de assets y validación por cada plataforma habilitada; sin esa evidencia, la recomendación es mantener Dart.

## Contexto
El worker actual evita FFT en UI. C11 se justifica solo si reduce costo/latencia reproduciblemente y conserva el resultado.

## Decisión
Callback no realiza FFT, bloqueo, asignación dinámica ni espera activa. Submit y lectura Dart son de intento único. El hilo espera con primitivas del sistema operativo entre ventanas. El cierre del servicio espera la confirmación del isolate una vez unido el hilo C.

## Consecuencias
- Fallback Dart conserva compatibilidad.
- El benchmark Linux 7.0 x86_64 / Intel i5-10300H / GCC 13.3 con N=4096 midió Dart 85/89/124 µs p50/p95/p99 frente a C 344/478/526 µs de tiempo interno. La latencia submit→snapshot fue 1.987/2.137/2.192 ms con sondeo de 1 ms.
- Los datos no son comparables a latencia de dispositivo: miden un vector sintético y un hilo nativo local. C no se habilita por defecto y faltan medidas AOT Android/macOS/iOS.
- Probar protocolo de memoria y assets en cada arquitectura antes de cambiar el valor predeterminado.

## Actualización de evidencia: benchmark AOT

- La comparación Linux previa fue un microbenchmark JIT en un host; no basta para decidir adopción multiplataforma.
- CI #1127 implementa la matriz AOT Linux/macOS: 300 ventanas por host, 0 pérdidas; registra percentiles, CPU del proceso, tamaño exacto de buffers nativos y RSS orientativo. Linux reportó Dart/C p50 de 98/84.6 µs y entrega p50 1999 µs; macOS 84/57 µs y entrega p50 3125 µs, con p99 interno C de 288 µs.
- La matriz mide targets que construyen y cargan el backend. Windows/Android/iOS continúan en fallback mientras no tengan assets validados y benchmarks propios.
- La activación sigue opt-in: el benchmark informa pero no habilita automáticamente el worker. El costo CPU total por ventana fue 154–176 µs y la entrega 2–3 ms incluyendo sondeo; no se demuestra una mejora de latencia de extremo a extremo ni eficiencia CPU.
- Decisión de empaquetado para esta iteración: no añadir assets nuevos ni habilitar C en builds de producto; el fallback Dart sigue predeterminado. La mediana de FFT C es menor en ambos hosts, pero la cola macOS y la ruta paralela/sondeo dejan mayor costo global sin beneficio observable de análisis. Reabrir empaquetado solo con una medición de pipeline real que demuestre mejora reproducible por target.
