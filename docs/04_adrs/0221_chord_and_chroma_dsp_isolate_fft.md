# ADR 0221: Analisis de Acordes, Croma y Espectro en el Isolate DSP con FFT Unica (A2-US-1.5)

- **Estado:** Aprobado
- **Fecha:** 2026-12-01
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIO-2026-110](../03_technical_specifications/chord_and_chroma_dsp_isolate_fft_specification.md) y [PLAN-P1-AUDIO-2026-110](../05_implementation_plans/plan_a2_us_1_5_chord_and_chroma_dsp_isolate.md)
- **Extiende:** [ADR 0214](0214_acoustic_telemetry_bus_and_vsync_coalescing.md) y [ADR 0218](0218_zero_copy_capture_pipeline_and_effective_sample_rate.md)

---

## 1. Contexto

La Auditoria Forense Integral v2 (`UI-03`, `DSP-07`, `DSP-22`) detecto tres fallos acoplados en el analisis armonico en vivo:

1. Al activarse el reconocimiento de acordes, `TunerViewModel` procesaba la ventana de telemetria (`1024` muestras) en el Isolate de UI invocando sucesivamente `PolyphonicMultiToneDetector.detectFromSamples` (DFT de 45 notas) y `ChromaVectorCalculator.calculateFromSamples` (DFT de 88 notas), generando ~70 M de evaluaciones trigonometricas por segundo en el hilo de interfaz.
2. Con 1024 muestras a 44.1 kHz ($\Delta f = 43.07\text{ Hz}$), la fuga espectral de ventana Hann mezclaba semitonos adyacentes y clasificaba una triada de Do mayor (`C4-E4-G4`) como `C#dim`, mientras el `sampleRate` estaba fijado a `44100.0 Hz` en varios puntos del calculo y en los widgets `HarmonicSpectrogramModal` y `PolyphonicLiveVoicingWidget`.
3. `HarmonicSpectrogramModal.build()` y `PolyphonicLiveVoicingWidget` calculaban la DFT sincrona dentro de `build()` en el Isolate de UI.

---

## 2. Decision

1. **Motor FFT radix-2 unico y preasignado en dominio (`Radix2FftEngine`):**
   Se implementa en `lib/core/audio/domain/radix2_fft_engine.dart` (Dart puro sin dependencias de features, UI ni `dart:isolate`) con permutacion bit-reversal, tablas de twiddle `cos`/`sin`, cache de ventanas Hann precalculadas y buffers scratch reutilizables para tamanos $\ge 4096$.
2. **Calculo completo dentro del Isolate DSP (`PitchAnalysisPipeline` + `PitchDetectorService`):**
   `PitchAnalysisPipeline` mantiene una ventana deslizante de al menos `4096` muestras (`4096` para `fs <= 48000 Hz`, `8192` para `96000 Hz`), ejecuta una unica FFT por hop cuando el analisis polifonico esta activo o se confirma un tono fundamental, y extrae de ese mismo espectro el cromagrama, las voces polifonicas, el acorde reconocido y la serie armonica H1-H8 (`TimbreAnalysisResult`) utilizando el `sampleRate` efectivo real y el `a4Ref` vigente.
3. **Entrega por telemetria sin recomputacion en UI:**
   `PitchDetectorService` expone `onSpectralAnalysis` (`DspSpectralAnalysisFrame`), que `TunerViewModel` publica en `AcousticTelemetryBus` (`chord` y `spectrum`) sin ejecutar DFT en `onAudioWindowCaptured` ni disparar `notifyListeners()`. `HarmonicSpectrogramModal` y `PolyphonicLiveVoicingWidget` consumen `telemetryBus` (con respaldo `HarmonicSeriesAnalyzer.analyzeAsync` fuera del hilo UI).
4. **Completitud del corpus de acordes:**
   Se incorporan `ChordQuality.diminished7` (`dim7`) y `ChordQuality.halfDiminished7` (`m7b5`) y desambiguacion de raiz por nota del bajo (`+0.06` de desempate sobre la similitud de coseno sin inflar `confidence`), reactivando los 24 casos del corpus sin skips artificiales.

---

## 3. Consecuencias

### 3.1 Positivas
- Se elimina la carga trigonometrica del Isolate de UI durante captura en vivo (~250x reduccion de costo de computo espectral usando una unica FFT con tablas precalculadas).
- La clasificacion de acordes y croma usa ventana $\ge 4096$ y `sampleRate` efectivo real, corrigiendo `C mayor -> C#dim` y desviaciones a 48/96 kHz.
- Precision del 100 % en el corpus canonico de 24 acordes (triadas, suspendidos, septimas e inversiones) sin skips artificiales.
- Cero violaciones nuevas de arquitectura (`ARCH-07` / `core/` aislado de `features/`).

### 3.2 Compromisos y Mitigaciones
- `processChordSamples` en `TunerViewModel` se conserva para invocaciones directas desde `ModularRackViewModel` o pruebas unitarias existentes, pero ahora delega en una sola pasada FFT de `PolyphonicMultiToneDetector` y nunca es llamado desde `onAudioWindowCaptured`.
- La ventana minima de 4096 muestras implica ~92.9 ms de historial a 44.1 kHz (85.3 ms a 48/96 kHz), equivalente al tamano ya usado por el afinador MPM.

---

## 4. Verificacion

- `test/golden_acoustic/chord_recognition_corpus_24_test.dart` (24/24 casos sin skips) y `test/golden_acoustic/chord_truth_corpus_test.dart` (regresion C mayor 4096 vs 1024, tasas 44.1/48/96 kHz y >= 95 % en triadas/septimas).
- `test/features/chord_analyzer/`, `test/features/tuner/`, `test/features/acoustic_lab/` y `test/core/architecture/` en verde; `flutter analyze --no-pub` con 0 issues.
