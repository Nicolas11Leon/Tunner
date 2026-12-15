# TUNER-10: medición de la tabla armónica

Fecha: 2026-12-15. Entorno: Linux x86_64, Dart local en modo JIT.

Se ejecutó `dart run tool/benchmark_harmonic_salience.dart`. La comparación
calcula los mismos índices MIDI para los cinco armónicos de candidatos 40 a 84.

```text
direct_us=24662 cached_us=2748 checksum=35370000
```

La suma de comprobación coincide. La medición incluye el coste inicial de
configurar la tabla. Es una microprueba de índices; no mide latencia de captura
ni consumo energético. Repetir en dispositivos objetivo antes de establecer
presupuestos de rendimiento.
