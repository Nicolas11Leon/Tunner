# Spike 011: Worker C11 de espectro frente a FFT Dart

- **Estado:** En progreso
- **Fecha:** 2026-12-13
- **Issue:** [DSP-05 / #652](https://github.com/Nicolas11Leon/Tunner/issues/652)
- **PR documental relacionado:** [#907](https://github.com/Nicolas11Leon/Tunner/pull/907)
- **Plan:** [PLAN-DSP05](../01_implementation_plans/plan_dsp05_native_spectrum_worker.md)
- **ADR:** [ADR-0310](../04_adrs/0310_dsp05_native_spectrum_worker.md)

## Pregunta

¿Un hilo de FFT C11 con publicación lock-free reduce el costo del worker Dart sin alterar espectro, callback ni lifecycle?

## Contrato comparado

- FFT radix-2 compleja in-place, `N=4096` a 44.1 kHz (`Δf=10.7666 Hz`), Hann simétrica `w[n]=0.5(1-cos(2πn/(N-1)))`.
- Magnitud calibrada al pico: `2/Σw[n]`; DC y Nyquist usan la mitad de ese factor. El vector tiene `N/2+1` bins.
- Entrada determinista: suma de senos 440 Hz y 1320 Hz, amplitudes 0.70 y 0.13.
- La ruta C usa ventana, twiddles y scratch preasignados; copia una ventana a ring SPSC de 2 slots y publica por slot de snapshot protegido por pin atómico. Leer o someter nunca espera. El pipeline productivo conserva magnitudes Dart del frame actual; solo observa la publicación C con fines experimentales, pues falta propagar identidad de frame.
- El pipeline conserva la FFT Dart cuando no hay snapshot nuevo. El worker nativo se crea solo si `useNativeSpectrumWorker=true`; el valor predeterminado es falso.

## Exactitud y lifecycle

La prueba `test/features/tuner/native_spectrum_worker_test.dart` compara todos los bins contra `Radix2FftEngine` con tolerancia absoluta `1e-9`, y valida tono compuesto, impulso, silencio, geometría inválida, saturación de cola sin bloqueo, consumo asíncrono desde `PitchAnalysisPipeline` y cierre del servicio que espera el `join` antes de terminar el isolate. Se añadieron casos para N=4096/8192 con seis bins repartidos y 400 ciclos concurrentes que exigen que cada snapshot corresponda íntegramente a una de dos ventanas válidas; los siete casos pasan en CI #1123.

## Benchmark local

Comando:

```sh
cmake -S native/dsp -B build/native -DCMAKE_BUILD_TYPE=Release
cmake --build build/native --parallel 2
dart run tool/bench_dsp05_native_spectrum_worker.dart
```

La baseline JIT se complementa con CI #1127, que compila y ejecuta el benchmark AOT en Linux y macOS. Cada host procesa 300 ventanas sintéticas y reporta percentiles, CPU del proceso, memoria fija reservada, delta RSS y pérdidas. No activa C por defecto ni sustituye dispositivos reales.

| Host AOT | FFT Dart p50/p95/p99 | FFT C p50/p95/p99 | Submit→snapshot p50/p95/p99 | CPU proceso / ventana | Memoria nativa | RSS delta | Ventanas |
|---|---:|---:|---:|---:|---:|---:|---:|
| Linux | 98/106/117 µs | 84.6/87.6/93.0 µs | 1999/2007/2025 µs | 154 µs | 246088 B | +573440 B | 300/300, 0 pérdidas |
| macOS | 84/103/107 µs | 57/198/288 µs | 3125/3527/3583 µs | 176 µs | 246112 B | +360448 B | 300/300, 0 pérdidas |

La latencia submit→snapshot incluye espera/sondeo con timer de 1 ms y no es latencia de audio. El costo CPU es del proceso entero (benchmark Dart, worker y sondeo), no del hilo C aislado. RSS es una lectura aproximada dependiente del SO. Aunque la mediana de cálculo C es menor, su cola macOS alcanza 288 µs p99 y la entrega supera 2–3 ms; estos datos no justifican cambio del backend predeterminado.

Entorno: Linux Mint 22.3, kernel 7.0.0-44-generic, x86_64, Intel Core i5-10300H, GCC 13.3.0, Flutter 3.41.9 / Dart 3.11.5. El benchmark calienta Dart con 50 ventanas y mide 300. Los tiempos del hilo C usan `CLOCK_MONOTONIC` alrededor de ventana + FFT + magnitudes + publicación. La métrica submit→snapshot consulta con timer de 1 ms, por lo que incluye ese sondeo.

| Ruta | p50 | p95 | p99 | Máximo |
|---|---:|---:|---:|---:|
| FFT Dart síncrona | 85 µs | 89 µs | 124 µs | 292 µs |
| C11: cálculo interno por ventana | 344 µs | 478 µs | 526 µs | 529 µs |
| C11: submit a snapshot observado | 1.987 ms | 2.137 ms | 2.192 ms | 6.382 ms |

Se completaron 300 snapshots y no hubo ventanas descartadas. La FFT Dart fue ~4.0 veces más rápida en tiempo de cálculo en este host; el worker C se ejecuta solo como instrumentación paralela; el pipeline continúa usando Dart para evitar asociar un snapshot atrasado al frame actual. El benchmark no justifica habilitarlo por defecto. La latencia submit→snapshot no mide latencia de audio ni de UI.

## Límites y trabajo restante

- Microbenchmark JIT/host, una entrada sintética y un tamaño FFT. No mide memoria RSS sostenida, batería, CPU bajo otras cargas ni latencia AOT de dispositivo.
- CI #1127 valida el benchmark AOT Linux/macOS; Windows/Android/iOS todavía no empaquetan el backend C11.
- El barrido, 400 lecturas concurrentes y estrés sostenido pasan en CI #1130. El estrés ejecuta 10.000 intervalos de 1 ms con ráfagas de 16 ventanas y recrea el worker 20 veces al alternar N=4096/8192; cada snapshot leído coincide con la FFT Dart de su geometría.
- El worker C11 POSIX está probado localmente solo en Linux. Windows compila un stub y conserva Dart; Android Release compila el fallback pero no incluye la biblioteca C11. iOS/macOS y el empaquetado del asset todavía requieren validación en CI/dispositivo.
- Mantener backend desactivado por defecto hasta que la medición por target demuestre mejora de latencia del isolate sin elevar el costo total de CPU ni descartar espectros.
