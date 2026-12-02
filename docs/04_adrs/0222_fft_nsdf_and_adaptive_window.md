# ADR 0222: NSDF por FFT (Wiener-Khinchin), Ventana Adaptativa, Descarte de Backlog y Refinamiento Espectral > 2 kHz (A2-US-1.12)

- **Estado:** Aprobado
- **Fecha:** 2026-12-01
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIO-2026-112](../03_technical_specifications/fft_nsdf_adaptive_window_and_backlog_specification.md) y [PLAN-P1-AUDIO-2026-112](../05_implementation_plans/plan_a2_us_1_12_fft_nsdf_and_adaptive_window.md)
- **Complementa:** [ADR 0218](0218_zero_copy_capture_pipeline_and_effective_sample_rate.md), [Spike 002](../spikes/002_pitch_latency_by_platform.md)

---

## 1. Contexto

Tras la auditoria de rendimiento (`Spike 005` y hallazgos `DSP-02`..`DSP-06`, issue `#321`), persistian cuatro limitaciones en el pipeline de afinacion:

1. `McleodPitchMethod.computeNsdf` evaluaba la autocorrelacion cruzada en el dominio temporal con complejidad $O(N \cdot L)$, consumiendo ~7.1-8.0 ms por hop a 44.1/48 kHz y ~29 ms a 96 kHz (excediendo el presupuesto en tiempo real).
2. `NativeDspFfiBridge` existia en infraestructura (`libtunner_dsp`), pero el Isolate DSP (`PitchDetectorService`) instanciaba `PitchAnalysisPipeline()` sin puente FFI.
3. La ventana fija de `4096` muestras (necesaria para resolver $A_0 = 27.5\text{ Hz}$) imponia ~85-93 ms de latencia fisica incluso en guitarra ($82.41\text{ Hz}$) o voz ($65\text{ Hz}$), y el Isolate DSP carecia de politica de descarte ante acumulacion de cola.
4. En el registro agudo $> 2\text{ kHz}$ (`DSP-02`), `48000_harmonicInverseSqrtH_F#7` y `48000_harmonicInverseSqrtH_B7` presentaban un sesgo fino residual (+3.97 a +4.94 cents) por atenuacion del nucleo Lanczos-8 cerca de Nyquist.

---

## 2. Decision

1. **NSDF $O(N \log N)$ por Wiener-Khinchin con FFT real empaquetada (C99 FFI + fallback Dart puro).**
   - `native/dsp/tunner_dsp.{h,c}` incorpora `tunner_nsdf_fft_scratch_size` y `tunner_nsdf_fft` en doble precision sobre un buffer scratch suministrado por el llamador (sin `malloc`/`free` por hop), manteniendo intactas las funciones previas (`tunner_apply_gain`, `tunner_vector_sum`, `tunner_autocorrelate`).
   - `INativeDspBridge` incorpora `computeNsdf(Float64List input, Float64List nsdfOut, int maxLag)`. `McleodPitchMethod.computeNsdf` delega a `bridge.computeNsdf` si el motor nativo esta cargado, conserva compatibilidad con puentes de prueba basados en `autoCorrelate`, y usa una implementacion equivalente por FFT real empaquetada en Dart puro con buffers preasignados en `McleodScratch` cuando no hay libreria nativa.
   - Se descarto usar FFT en `float` de 32 bits para NSDF porque la perdida de rango dinamico frente a sumas de energia en `double` afectaba la paridad numerica sub-cent en senales de baja amplitud.

2. **Carga de `NativeDspFfiBridge` dentro del Isolate DSP (`PitchDetectorService`).**
   - Cada worker Isolate crea y posee su propia instancia de `NativeDspFfiBridge` (no compartible entre Isolates) usando carga segura por bundle (ADR A2-US-0.8; opcionalmente `nativeLibraryPath` explicito para pruebas), la inyecta en `PitchAnalysisPipeline`, y la libera deterministamente en el cierre del worker.

3. **Ventana adaptativa por instrumento y hop en tiempo real de `256-512` muestras.**
   - `TunerDspConstants.subBassWindowThresholdHz = 55.0` ($A_1$). Instrumentos con frecuencia minima efectiva $\ge 55.0\text{ Hz}$ (guitarra, voz, chelo, violin, flauta) adaptan su ventana a `2048` muestras a `44.1/48 kHz` (`4096` a `96 kHz`, `1024` a `16 kHz`); instrumentos bajo `55.0 Hz` (bajo electrico, contrabajo, tuba, piano $A_0$) y el modo universal abierto conservan `4096` muestras (`8192` a `96 kHz`).
   - `TunerDspConstants.realtimeHopSamples(N)` acota el hop del worker a `[256, 512]` (`512` a 44.1/48/96 kHz, `256` a 16 kHz), manteniendo `hopSamples(N) = N/4` para compatibilidad de pruebas previas.
   - `PitchAnalysisPipeline` preserva `_sliding` sin realocar cuando el cambio de instrumento conserva el mismo $N$.

4. **Politica de descarte de backlog en productor y worker.**
   - Con `maxBacklogFrameAgeMicros = 45000` (45 ms, ~4 hops de 512 muestras a 44.1 kHz) y `maxInFlightBacklogFrames = 4`, el productor descarta cuadros nuevos si la cola en vuelo supera el presupuesto antes de asignar `TransferableTypedData`, y el worker descarta cualquier cuadro cuya marca temporal exceda los 45 ms devolviendo acuse ligero, contabilizado en `PitchDetectorService.droppedBacklogFrames`.

5. **Refinamiento espectral con ventana de Hann por encima de `2000 Hz`.**
   - Cuando MPM localiza una fundamental $> 2000\text{ Hz}$, `_refineHighFrequencySpectralPeak` evalua la DTFT con ventana de Hann via algoritmo de Goertzel y recurrencia de Chebyshev en una vecindad acotada ($\pm 25\text{ cents}$) con 3 rondas de zoom parabolico, eliminando el sesgo fino sin perder la inmunidad a saltos de octava del MPM.

---

## 3. Consecuencias

### 3.1 Positivas
- Reduccion medida de latencia de NSDF (Linux x64 AOT, `Spike 002`): de `8.004 ms` a `0.220 ms` p50 en C FFI (`36.4x`) y `0.275 ms` en Dart FFT (`29.1x`) para $N=4096$ a `44100 Hz`; y en `96000 Hz` ($N=8192$) de `34.737 ms` a `0.657 ms` en C FFI (`52.9x`), habilitando ejecucion holgada en tiempo real (`10.8%` de carga p50 frente a `137.4%` previo).
- Latencia fisica reducida a la mitad (`2048` muestras) para guitarra y voz con refresco cada `10.7-11.6 ms` (`hop = 512`).
- Resolucion y reactivacion de los casos `DSP-02` $> 2\text{ kHz}$ (`48000_harmonicInverseSqrtH_F#7` y `48000_harmonicInverseSqrtH_B7`) en `test/golden_acoustic/pitch_truth_corpus_test.dart`.
- Sin violaciones de Clean Architecture (`domain/` permanece 100% Pure Dart) ni binarios `.so` en la raiz del repositorio.

### 3.2 Compromisos y Mitigaciones
- Los proyectos Xcode de macOS e iOS aun no compilan ni enlazan `native/dsp`, por lo que en esas plataformas el Isolate DSP opera automaticamente con el fallback FFT en Dart puro (`0.15-0.50 ms` por hop en desktop/movil moderno) hasta que se integren en Xcode.
- Los 10 casos restantes de `DSP-02` por debajo de `2 kHz` (`pureSineNoise30dB` entre `C1` y `D3`) corresponden a varianza finita de ruido blanco `-30 dB` sobre 3 puntos de NSDF y permanecen documentados como skips conocidos sin relajar la tolerancia de `1.0 cent`.

---

## 4. Verificacion

- `scripts/build_native_dsp.sh` compila `build/native/libtunner_dsp.so` sin advertencias.
- `tool/bench_pitch_latency_by_platform.dart` ejecutado en AOT con mediciones reales en `docs/spikes/002_pitch_latency_by_platform.md`.
- `test/features/tuner/a2_us_1_12_fft_nsdf_adaptive_window_test.dart`, `test/golden_acoustic/pitch_truth_corpus_test.dart`, `test/core/audio/`, `test/core/architecture/` y `flutter analyze --no-pub` en verde.
