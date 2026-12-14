# Plan de Implementacion: Analisis de Acordes, Croma y Espectro en Isolate DSP (A2-US-1.5 / Issue #314)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-AUDIO-2026-110`
- **Titulo de la Implementacion:** Analisis de Acordes y Croma dentro del Isolate DSP con Ventana >= 4096 y FFT Unica Reutilizada
- **Fase del Proyecto:** `Fase P1 (Auditoria v2 - Estabilidad y Rendimiento)`
- **Estado:** `Aprobado`
- **ADR Relacionado:** [ADR 0221](../04_adrs/0221_chord_and_chroma_dsp_isolate_fft.md)
- **Documento Funcional Base:** [DOC-AUDIO-2026-110](../03_technical_specifications/chord_and_chroma_dsp_isolate_fft_specification.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Eliminar el computo de DFT pesada (~70 M trig/s) en el Isolate de UI y corregir la mala clasificacion de acordes producida por ventanas de 1024 muestras y frecuencias de muestreo hardcodeadas a `44100.0 Hz`, moviendo la extraccion de espectro FFT ($\ge 4096$ muestras), croma, descomposicion multitonal, reconocimiento de acordes y serie armonica H1-H8 al Isolate DSP con una sola FFT reutilizada y tablas/ventanas precalculadas.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Motor `Radix2FftEngine` puro en `lib/core/audio/domain/`.
  - Integracion de FFT unica, croma, acordes y armonicos en `PitchAnalysisPipeline` y `PitchDetectorService`.
  - Actualizacion de `ChromaVectorCalculator`, `PolyphonicMultiToneDetector`, `PolyphonicChordRecognizer`, `ChordQuality` y `HarmonicSeriesAnalyzer`.
  - Migracion de `TunerViewModel`, `AcousticTelemetryBus`, `HarmonicSpectrogramModal`, `PolyphonicLiveVoicingWidget` y `ChordAnalyzerModal` para consumir resultados precalculados sin recomputacion DFT en UI.
  - Reactivacion completa del corpus de 24 acordes y pruebas de regresion en `test/golden_acoustic/` y `test/features/chord_analyzer/`.
- **Excluido (Out-of-Scope):**
  - Migracion de NSDF/MPM a FFT (`A2-US-1.12` / Issue #321).
  - Vocabulario extendido de acordes con slash chords e inversiones complejas (`A2-US-3.7` / Issue #337).
  - Motor nativo en C/FFI (`miniaudio`, Fase P4).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK / Flutter SDK del entorno del proyecto.
  - Cero paquetes externos nuevos: toda la matematica FFT radix-2 y ventana Hann reside en Pure Dart (`dart:math`, `dart:typed_data`).
- **Riesgo Tecnologico:**
  - Introduce dependencias nativas o FFI? No.
  - Afecta el rendimiento del bucle principal de Flutter? Lo mejora drasticamente al retirar la carga trigonometrica del Isolate de UI.
  - Cumplimiento ARCH-07: `Radix2FftEngine` vive en `core/audio/domain/` sin importar `features/`, `dart:io`, `dart:isolate` ni `package:flutter/`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Reproduccion del Defecto y Capa de Dominio (Modelos y Motor FFT)
- [ ] Escribir pruebas de reproduccion del defecto (`C mayor` con 1024 vs 4096 muestras, `sampleRate` 48 kHz vs 44.1 kHz, cero recomputacion en UI).
- [ ] Implementar `Radix2FftEngine` en `lib/core/audio/domain/radix2_fft_engine.dart` con bit-reversal, tablas seno/coseno, ventana Hann precalculada y buffers scratch reutilizables.
- [ ] Actualizar `TunerDspConstants` (`spectralWindowSamples >= 4096`), `ChordQuality` (`diminished7`, `halfDiminished7`), `ChromaVectorCalculator`, `PolyphonicChordRecognizer` (desambiguacion por bajo) y `PolyphonicMultiToneDetector` para operar sobre una unica FFT.
- [ ] Agregar `analyzeFromMagnitudeSpectrum` en `HarmonicSeriesAnalyzer` y propagar `sampleRate` real.

### Paso 2: Capa de Infraestructura / Datos (Isolate DSP)
- [ ] Integrar `Radix2FftEngine`, croma, acordes y analisis timbrico en `PitchAnalysisPipeline`.
- [ ] Extender `IPitchDetectorService` y `PitchDetectorService` con `onSpectralAnalysis` (`DspSpectralAnalysisFrame`) y sincronizacion de `chordRecognitionEnabled` y `referencePitch` al worker Isolate (incluyendo reinicios).

### Paso 3: Capa de Presentacion (TelemetryBus, ViewModel y Widgets)
- [ ] Enriquecer `AcousticSpectrumTelemetry` con `timbreAnalysis` y `sampleRateHz` real.
- [ ] Actualizar `TunerViewModel` para consumir `onSpectralAnalysis` sin ejecutar DFT en `onAudioWindowCaptured` ni `notifyListeners()` en callbacks de audio.
- [ ] Actualizar `HarmonicSpectrogramModal`, `PolyphonicLiveVoicingWidget` y `ChordAnalyzerModal` para consumir resultados precalculados desde `telemetryBus` (y `analyzeAsync` como respaldo fuera de UI).

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Reactivar los 24 casos en `test/golden_acoustic/chord_recognition_corpus_24_test.dart` (0 skips) y validar `test/golden_acoustic/chord_truth_corpus_test.dart` (>= 95% en triadas y 7as).
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-pub`, y `flutter test --no-pub` en `test/golden_acoustic/`, `test/features/chord_analyzer/`, `test/features/tuner/`, `test/features/acoustic_lab/`, `test/core/architecture/` y suites relacionadas.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` previo a la rama `audit2/p1/us-1-5-analisis-de-acordes-y-croma-dentro`.
- **Mitigacion Inmediata:** Reversion atomica de los commits de la rama o restauracion de la ruta de analisis por muestras mientras se conserva la ventana de 4096 muestras y el `sampleRate` efectivo.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a `AGENTS.md` (cero emojis, cero ciclos nuevos en `lib/`, dominio puro).
- [ ] Calculo de FFT, croma, acordes y espectro dentro del Isolate DSP con ventana >= 4096, Hann precalculada, una sola FFT reutilizada y `sampleRate` real.
- [ ] Spectrogram y voicing consumen resultados precalculados (`telemetryBus` / `analyzeAsync`), sin muestras crudas procesadas por DFT en el hilo UI.
- [ ] Corpus de acordes >= 95% para triadas y 7as en posicion fundamental sin skips artificiales.
- [ ] `flutter analyze --no-pub` con 0 issues, `dart format` limpio y suite de pruebas en verde.
- [ ] Documentacion tecnica, Caso de Uso y ADR 0221 completos.

### Robustez del test de captura bajo carga CI (2026-12-14)

El fake de entrada entrega chunks a cadencia derivada de `chunkSamples / sampleRate`, no encola toda la señal sincrónicamente. Esto evita simular un productor instantáneo que llena innecesariamente el backlog del isolate, manteniendo verificación real del flujo de captura sin ampliar el timeout funcional.
