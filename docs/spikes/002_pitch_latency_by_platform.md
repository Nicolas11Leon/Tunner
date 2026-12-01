# Spike 002: Latencia de Deteccion de Pitch por Algoritmo, Ventana Adaptativa y Plataforma

**Fecha:** 2026-12-01  
**Autor:** Equipo Tunner  
**Relacionado:** A2-US-1.12 (Issue #321), [ADR 0222](../04_adrs/0222_fft_nsdf_and_adaptive_window.md), [ADR 0218](../04_adrs/0218_zero_copy_capture_pipeline_and_effective_sample_rate.md), [Spike 005](005_pitch_pipeline_cost_per_hop_by_sample_rate.md)

---

## 1. Objetivo

Medir en ejecucion AOT real la reduccion de latencia por hop al reemplazar la NSDF directa $O(N \cdot L)$ por el teorema de Wiener-Khinchin via FFT real empaquetada ($O(N \log N)$) en Dart puro y en C99 FFI (`libtunner_dsp.so`), junto con la ventana adaptativa por instrumento (`2048` vs `4096` a `44.1/48 kHz`) y hop en tiempo real de `512` muestras, y documentar el comportamiento real de empaquetado, FFI y captura por plataforma (Linux, Android, Windows, macOS e iOS).

---

## 2. Metodologia de Medicion (Linux x64 AOT)

- **Herramienta reproducible:** `tool/bench_pitch_latency_by_platform.dart` compilada en binario AOT (`dart compile exe`) y enlazando `build/native/libtunner_dsp.so` compilado con `scripts/build_native_dsp.sh` (`gcc` 13.3.0, `-O3 -fPIC`).
- **Entorno fisico medido:**
  - Sistema operativo: `Linux 7.0.0-31-generic x86_64`
  - CPU: `Intel(R) Core(TM) i5-10300H CPU @ 2.50GHz` (8 hilos logicos; ejecucion monohilo por caso)
  - Dart SDK: `3.11.5 (stable)` (`linux_x64`)
- **Regimen:** `40` iteraciones de calentamiento seguidas de `300` iteraciones medidas con `Stopwatch` monotono para cada combinacion de tamano de ventana $N$, frecuencia de muestreo $f_s \in \{44100, 48000, 96000\}\text{ Hz}$ y motor (`dart_direct_OnL`, `dart_fft_wk`, `c_ffi_fft_wk`).

---

## 3. Resultados Reales Medidos en Esta Maquina

### 3.1 Microbenchmark de NSDF (`computeNsdfDirect` vs `computeNsdf` FFT Dart vs C99 FFI)

| Motor | $N$ | $f_s$ (Hz) | $f_0$ (Hz) | $\tau_{\max}$ | p50 (ms) | p95 (ms) | max (ms) | Aceleracion vs $O(N \cdot L)$ (p50) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `dart_direct_OnL` | 2048 | 44100 | 440.0 | 1764 | 2.8420 | 5.1830 | 8.0160 | 1.0x |
| `dart_fft_wk` | 2048 | 44100 | 440.0 | 1764 | 0.1600 | 0.2560 | 0.2750 | 17.8x |
| `c_ffi_fft_wk` | 2048 | 44100 | 440.0 | 1764 | 0.1270 | 0.1590 | 0.3290 | 22.4x |
| `dart_direct_OnL` | 4096 | 44100 | 27.5 | 1764 | 8.0040 | 11.2860 | 13.8280 | 1.0x |
| `dart_fft_wk` | 4096 | 44100 | 27.5 | 1764 | 0.2750 | 0.5090 | 0.5420 | 29.1x |
| `c_ffi_fft_wk` | 4096 | 44100 | 27.5 | 1764 | 0.2200 | 0.2860 | 0.3470 | 36.4x |
| `dart_direct_OnL` | 2048 | 48000 | 440.0 | 1920 | 2.7550 | 4.6520 | 6.4680 | 1.0x |
| `dart_fft_wk` | 2048 | 48000 | 440.0 | 1920 | 0.1410 | 0.2450 | 0.2700 | 19.5x |
| `c_ffi_fft_wk` | 2048 | 48000 | 440.0 | 1920 | 0.0970 | 0.1470 | 0.1700 | 28.4x |
| `dart_direct_OnL` | 4096 | 48000 | 27.5 | 1920 | 7.8830 | 12.5130 | 15.4950 | 1.0x |
| `dart_fft_wk` | 4096 | 48000 | 27.5 | 1920 | 0.2750 | 0.4330 | 0.4830 | 28.7x |
| `c_ffi_fft_wk` | 4096 | 48000 | 27.5 | 1920 | 0.2180 | 0.2730 | 0.3430 | 36.2x |
| `dart_direct_OnL` | 4096 | 96000 | 440.0 | 3840 | 13.5530 | 20.7680 | 52.0230 | 1.0x |
| `dart_fft_wk` | 4096 | 96000 | 440.0 | 3840 | 0.4360 | 0.6370 | 2.4290 | 31.1x |
| `c_ffi_fft_wk` | 4096 | 96000 | 440.0 | 3840 | 0.3000 | 0.3440 | 0.3690 | 45.2x |
| `dart_direct_OnL` | 8192 | 96000 | 27.5 | 3840 | 34.7370 | 56.3930 | 70.1970 | 1.0x |
| `dart_fft_wk` | 8192 | 96000 | 27.5 | 3840 | 0.7800 | 1.1290 | 1.7500 | 44.5x |
| `c_ffi_fft_wk` | 8192 | 96000 | 27.5 | 3840 | 0.6570 | 1.0000 | 2.2660 | 52.9x |

### 3.2 Coste Completo por Hop de `PitchAnalysisPipeline.processPcm16` ($H = 512$ muestras)

| Motor | Perfil adaptativo | $f_s$ (Hz) | $N$ | $H$ | Presupuesto $H/f_s$ (ms) | p50 (ms) | p95 (ms) | max (ms) | Carga p50 (%) | Carga p95 (%) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `dart_fft_fallback` | `guitar_adaptive_2048` | 44100 | 2048 | 512 | 11.61 | 0.1500 | 0.2670 | 0.3010 | 1.29 | 2.30 |
| `dart_fft_fallback` | `voice_adaptive_2048` | 44100 | 2048 | 512 | 11.61 | 0.1580 | 0.2900 | 0.3140 | 1.36 | 2.50 |
| `dart_fft_fallback` | `bass_a0_4096` | 44100 | 4096 | 512 | 11.61 | 0.3150 | 0.5910 | 0.6250 | 2.71 | 5.09 |
| `c_ffi_fft` | `guitar_adaptive_2048` | 44100 | 2048 | 512 | 11.61 | 0.1150 | 0.1840 | 0.2090 | 0.99 | 1.58 |
| `c_ffi_fft` | `voice_adaptive_2048` | 44100 | 2048 | 512 | 11.61 | 0.1120 | 0.1580 | 0.3460 | 0.96 | 1.36 |
| `c_ffi_fft` | `bass_a0_4096` | 44100 | 4096 | 512 | 11.61 | 0.2390 | 0.3330 | 0.3860 | 2.06 | 2.87 |
| `dart_fft_fallback` | `guitar_adaptive_2048` | 48000 | 2048 | 512 | 10.67 | 0.1590 | 0.2560 | 0.3440 | 1.49 | 2.40 |
| `dart_fft_fallback` | `voice_adaptive_2048` | 48000 | 2048 | 512 | 10.67 | 0.1560 | 0.2200 | 0.2830 | 1.46 | 2.06 |
| `dart_fft_fallback` | `bass_a0_4096` | 48000 | 4096 | 512 | 10.67 | 0.4990 | 0.6030 | 0.8190 | 4.68 | 5.65 |
| `c_ffi_fft` | `guitar_adaptive_2048` | 48000 | 2048 | 512 | 10.67 | 0.1110 | 0.1550 | 0.1840 | 1.04 | 1.45 |
| `c_ffi_fft` | `voice_adaptive_2048` | 48000 | 2048 | 512 | 10.67 | 0.1110 | 0.1570 | 0.1790 | 1.04 | 1.47 |
| `c_ffi_fft` | `bass_a0_4096` | 48000 | 4096 | 512 | 10.67 | 0.2390 | 0.3120 | 0.3470 | 2.24 | 2.93 |
| `dart_fft_fallback` | `guitar_adaptive_2048` | 96000 | 4096 | 512 | 5.33 | 0.3380 | 0.5470 | 0.6470 | 6.34 | 10.26 |
| `dart_fft_fallback` | `voice_adaptive_2048` | 96000 | 4096 | 512 | 5.33 | 0.4060 | 0.6130 | 0.9370 | 7.61 | 11.49 |
| `dart_fft_fallback` | `bass_a0_4096` | 96000 | 8192 | 512 | 5.33 | 0.7570 | 1.3040 | 3.1800 | 14.19 | 24.45 |
| `c_ffi_fft` | `guitar_adaptive_2048` | 96000 | 4096 | 512 | 5.33 | 0.2460 | 0.3140 | 0.3810 | 4.61 | 5.89 |
| `c_ffi_fft` | `voice_adaptive_2048` | 96000 | 4096 | 512 | 5.33 | 0.2460 | 0.3180 | 0.4040 | 4.61 | 5.96 |
| `c_ffi_fft` | `bass_a0_4096` | 96000 | 8192 | 512 | 5.33 | 0.5760 | 0.7630 | 0.8710 | 10.80 | 14.31 |

### 3.3 Lectura Tecnica de los Datos
1. **Eliminacion del cuello de botella de $96\text{ kHz}$:** en el Spike 005, `96000 Hz` con $N=8192$ consumia `29.30 ms` medianos (`137.4%` del presupuesto de `21.33 ms`). Con Wiener-Khinchin FFT y `H = 512` (presupuesto `5.33 ms`), `c_ffi_fft` baja a `0.576 ms` (`10.80%` de carga) y `dart_fft_fallback` a `0.757 ms` (`14.19%`).
2. **Latencia fisica de ventana y hop:** para guitarra y voz a `44.1/48 kHz`, la ventana adaptativa `2048` reduce a la mitad la latencia fisica de llenado ($46.4/42.7\text{ ms}$ en lugar de $92.9/85.3\text{ ms}$; primera estimacion $N/2 = 23.2/21.3\text{ ms}$) y el hop `512` entrega actualizaciones cada `10.67-11.61 ms` con solo `0.111-0.115 ms` de computo en C FFI (`~1.0%` de CPU del worker).

---

## 4. Analisis por Plataforma (Arquitectura de Captura, Empaquetado FFI y Latencia)

> Nota: Las mediciones numericas de la Seccion 3 fueron ejecutadas en esta maquina Linux x64. Para Android, Windows, macOS e iOS (no ejecutables localmente en este entorno Linux-only, ver ADR 0217) se documenta el estado real observado en los archivos de compilacion y captura del repositorio sin inventar mediciones no ejecutadas.

| Plataforma | Backend de captura (`record` / `StudioAudioInputEngine`) | Compilacion y carga FFI de `libtunner_dsp` | Ruta activa en Isolate DSP y consideraciones de latencia |
|---|---|---|---|
| **Linux** (medido) | `record` sobre PulseAudio/PipeWire; `SampleRateEstimator` descarta `500 ms` de arranque por rafagas de pre-buffer de ~250 ms (`DOC-AUDIO-2026-109`). | `linux/CMakeLists.txt` compila `native/dsp` (`-O3 -fPIC`) e instala `libtunner_dsp.so` en `<exeDir>/lib/libtunner_dsp.so`. `NativeDspFfiBridge` lo carga automaticamente desde el bundle. | **C99 FFT NSDF activo** (`0.11 ms` p50 @ 2048, `0.24 ms` @ 4096). En pruebas VM sin bundle aplica fallback Dart FFT (`0.15-0.50 ms` p50). |
| **Windows** | `record` sobre WASAPI; sujeto a pre-buffer inicial (~250 ms) mitigado por `SampleRateEstimator` y descarte de backlog (`45 ms`). | `windows/CMakeLists.txt` compila `native/dsp` (`/O2`) e instala `tunner_dsp.dll` junto al ejecutable (`<exeDir>/tunner_dsp.dll`). `NativeDspFfiBridge` resuelve esa ruta exacta. | **C99 FFT NSDF activo** en builds nativos de Windows; fallback Dart FFT si la DLL falta. |
| **Android** | `record` sobre AudioRecord / AAudio segun dispositivo. El NDK puede entregar `44100` o `48000 Hz` segun ruta hardware (`SampleRateEstimator` corrige en ~4.5 s). | `android/app/build.gradle.kts` configura `externalNativeBuild { cmake { path = file("../../native/dsp/CMakeLists.txt") } }`. `NativeDspFfiBridge` abre `DynamicLibrary.open('libtunner_dsp.so')` desde `jniLibs`. | **C99 FFT NSDF activo** en APK/AAB. La politica de descarte de backlog (`45 ms`) protege dispositivos ARM de gama baja ante throttling termico. |
| **macOS** | `record` sobre CoreAudio/AVFoundation; el plugin recorta frecuencias solicitadas a un maximo de `48000 Hz` (`RecorderFormatExtension.swift`, compensado por `StudioAudioInputEngine._defaultPlatformMaxSampleRate`). | `NativeDspFfiBridge` busca `<exeDir>/../Frameworks/libtunner_dsp.dylib`, pero el proyecto Xcode `macos/` **no** enlaza todavia `native/dsp` en su build. | **Fallback Pure Dart FFT NSDF activo** hasta integrar `libtunner_dsp.dylib` en Xcode (`~0.15-0.50 ms` p50 estimado equivalente en Apple Silicon/x64, pendiente medir en hardware macOS). |
| **iOS** | `record` sobre AVAudioEngine/CoreAudio; recorta a `48000 Hz` maximo (`StudioAudioInputEngine` negocia `<= 48000 Hz`). | `NativeDspFfiBridge` llama a `DynamicLibrary.process()`, pero el proyecto Xcode `ios/` **no** compila/enlaza `native/dsp` estaticamente todavia. | **Fallback Pure Dart FFT NSDF activo** hasta enlazar `tunner_dsp.c` en Xcode iOS (`NativeDspFfiBridge` cae limpiamente sin error cuando los simbolos no estan en el proceso). |

---

## 5. Reproduccion

```bash
./scripts/build_native_dsp.sh
dart compile exe tool/bench_pitch_latency_by_platform.dart -o build/bench_spike002
./build/bench_spike002
```
