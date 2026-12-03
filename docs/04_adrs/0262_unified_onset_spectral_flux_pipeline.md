# ADR-0262: Pipeline Unificado de Transcripción con Detección de Onsets por Spectral Flux y Caída de Energía

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Historia:** A2-US-7.1 (#368) [S1] (`MCP-19`)

---

## Contexto

Existían dos rutas de transcripción de audio WAV a partitura (`HierarchicalScore`) que operaban con algoritmos, parámetros y segmentadores independientes:
1. `tunner_transcribe_wav` (`AudioToScoreTranscriptionEngine`), que usaba `hopSize = 512`, `minClarity = 0.65` (en MCP) o `0.32` (por defecto), segmentación exclusivamente por cambio de `midiNumber`, y un filtro que descartaba segmentos `< 0.75 * secondsPerSubTick`.
2. `tunner_vocal_wav_to_score` (`OfflinePitchContourAnalyzer` + `VocalScoreConverter`), que usaba `hopSize = 1024`, `minClarity = 0.40`, segmentación por salto $\ge 0.8$ semitonos o silencio $> 120\text{ ms}$, y cuantización lineal sin `RhythmicQuantizer`.

Adicionalmente, `LiveTranscriptionEngine` fusionaba frames consecutivos con el mismo `noteName` sin detectar re-articulación. Esto provocaba resultados divergentes entre herramientas MCP, pérdida de notas cortas y fusión de notas repetidas (como múltiples `C4` consecutivas).

## Decisión

1. **Crear `OnsetDetector` en `lib/features/transcription/domain/onset_detector.dart`:**
   - Implementado en Pure Dart reutilizando `Radix2FftEngine` (`fftSize = 1024`, `hopSize = 512`).
   - Combina **Spectral Flux rectificado de media onda** con umbral adaptativo local y **detección de caída de energía RMS + re-ataque** (`energyDropRatio = 0.50`, `energyRiseRatio = 1.35`, periodo refractario `45 ms`).
2. **Crear `UnifiedTranscriptionPipeline` en `lib/features/transcription/domain/unified_transcription_pipeline.dart`:**
   - Centraliza la extracción MPM + detección de onsets, la segmentación sensible a re-articulación (dividiendo segmentos en cada onset incluso si `midiNumber` es idéntico), la retención de notas válidas ($\ge 50\text{ ms}$), y la cuantización canónica vía `RhythmicQuantizer`.
   - Expone también `segmentAndQuantizePitchTrack` para secuencias `TimedPitchSample` / frames discretos.
3. **Unificar consumidores:**
   - `AudioToScoreTranscriptionEngine` delega en `UnifiedTranscriptionPipeline`.
   - `VocalScoreConverter` incorpora `convertWavBytesToScore` y delega tanto la conversión de WAV como de `pitchTrack` en `UnifiedTranscriptionPipeline`.
   - `tunner_transcribe_wav` y `tunner_vocal_wav_to_score` usan el mismo pipeline unificado y parámetros consistentes.
   - `LiveTranscriptionEngine.processPitchFrame` añade soporte opcional de `isOnset` y `energyRms` para dividir notas repetidas en tiempo real.

## Consecuencias

- **Positivas:**
  - Paridad determinista entre `tunner_transcribe_wav` y `tunner_vocal_wav_to_score`.
  - Notas repetidas articuladas (`C4 -> C4 -> C4`) se transcriben como notas individuales sin fusión.
  - Notas cortas ($\ge 50\text{ ms}$) se conservan sin pérdida.
  - Arquitectura limpia 100% Pure Dart en `lib/features/transcription/domain/` sin dependencias de UI o red.
- **Negativas / Trade-offs:**
  - Añadir el cálculo FFT para *Spectral Flux* agrega un costo $O(N_{\text{fft}} \log N_{\text{fft}})$ por frame, mitigado al reutilizar `Radix2FftEngine` con `fftSize = 1024` y tablas trigonométricas cacheadas.
