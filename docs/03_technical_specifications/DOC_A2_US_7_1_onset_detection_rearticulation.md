# Especificación Técnica: Detección de Onsets y Segmentación con Re-articulación

## Metadatos del Documento

- **ID del Documento:** `DOC-TRANSCRIPTION-2026-007`
- **Título Oficial:** `Detección de Onsets por Spectral Flux + Caída de Energía y Pipeline Unificado de Transcripción`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Fase 7 (Audit 2)`
- **Autor / Revisor Principal:** `Tunner Engineering`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación resuelve tres defectos críticos en los motores de transcripción monofónica y vocal de Tunner: (1) la divergencia de resultados entre `tunner_transcribe_wav` (`AudioToScoreTranscriptionEngine`) y `tunner_vocal_wav_to_score` (`OfflinePitchContourAnalyzer` + `VocalScoreConverter`), (2) la fusión indebida de notas repetidas de igual altura (ej. múltiples `C4` consecutivas articuladas), y (3) la pérdida de notas cortas por umbrales inconsistentes de micro-segmentación.

Se introduce `OnsetDetector` en `lib/features/transcription/domain/onset_detector.dart` basado en *Spectral Flux* rectificado de media onda y detección de caídas de energía (*energy drop* + re-ataque), junto con `UnifiedTranscriptionPipeline` en `lib/features/transcription/domain/unified_transcription_pipeline.dart`, unificando todos los puntos de entrada de transcripción WAV, vocal y en vivo.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. **Fusión de notas repetidas:** `_segmentFrames` en `AudioToScoreTranscriptionEngine` solo dividía segmentos cuando cambiaba `isPitched` o `midiNumber`. `_segmentPitchTrack` en `VocalScoreConverter` solo dividía cuando $\Delta\text{semitonos} \ge 0.8$ o $\Delta t > 120\text{ ms}$. `LiveTranscriptionEngine` solo dividía cuando cambiaba `noteName` o había frames sin voz. En consecuencia, dos o más `C4` articuladas con caída de energía o ataque transitorio se fusionaban en una única nota larga.
2. **Pérdida de notas:** `_quantizeSegmentsToMeasures` descartaba o fusionaba segmentos menores a `0.75 * secondsPerSubTick` (~93.75 ms a 120 BPM), eliminando notas rápidas o staccato válidas de 50–90 ms.
3. **Divergencia entre transcriptores:** `tunner_transcribe_wav` y `tunner_vocal_wav_to_score` empleaban tamaños de salto distintos (`512` vs `1024`), umbrales de claridad distintos (`0.65`/`0.32` vs `0.40`), y cuantizadores distintos (`RhythmicQuantizer` vs redondeo directo), produciendo conteos de notas y compases incompatibles.

### 2.2 Fundamento Teórico / Físico / Musical
1. **Spectral Flux Rectificado de Media Onda:**
   $$\text{SF}[k] = \frac{1}{B} \sum_{b=0}^{B-1} \max\left(0,\; M_k[b] - M_{k-1}[b]\right)$$
   donde $M_k[b]$ es la magnitud del bin $b$ de la FFT Radix-2 con ventana Hann de tamaño $N_{\text{fft}} = 1024$ y $B = N_{\text{fft}}/2 + 1$. La rectificación de media onda captura incrementos súbitos de energía espectral (ataques de notas nuevas) ignorando decaimientos.
2. **Umbral Adaptativo Local:**
   $$\theta[k] = \mu_{\text{local}}[k] + \lambda \cdot \sigma_{\text{local}}[k] + \delta_{\text{floor}}$$
   evaluado sobre una ventana centrada de radio $R = 6$ frames ($\approx \pm 70\text{ ms}$ a $44.1\text{ kHz}$ con hop $512$), con $\lambda = 1.5$ y $\delta_{\text{floor}} = 0.004$.
3. **Detección por Caída de Energía (*Energy Drop* + Re-ataque):**
   Para la envolvente RMS por frame $E[k]$:
   - Se mantiene un pico local con decaimiento lento $E_{\text{peak}}[k] = \max(E[k], 0.96 \cdot E_{\text{peak}}[k-1])$.
   - Se registra un valle si $E[k] < r_{\text{drop}} \cdot E_{\text{peak}}[k]$ con $r_{\text{drop}} = 0.50$ ($\approx -6\text{ dB}$).
   - Se dispara un onset de re-articulación en el primer frame de recuperación donde $E[k] > \max(r_{\text{rise}} \cdot E_{\text{valley}},\; 2 \cdot E_{\text{silence}})$ con $r_{\text{rise}} = 1.35$, sujeto a un periodo refractario mínimo $\Delta t_{\min} = 45\text{ ms}$.
4. **Conversión Frecuencia-Nota (12-TET, $A_4 = 440\text{ Hz}$):**
   $$\text{cents} = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right)$$

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `OnsetDetector` debe detectar onsets tanto por picos de *Spectral Flux* como por caídas de energía seguidas de re-ataque.
- **REQ-02:** Dos o más notas repetidas consecutivas de igual altura (ej. `C4`, `C4`) articuladas con caída de amplitud o pausa breve ($\ge 30\text{ ms}$) deben segmentarse como notas independientes.
- **REQ-03:** `UnifiedTranscriptionPipeline` debe unificar la extracción, segmentación con onsets y cuantización rítmica detrás de `AudioToScoreTranscriptionEngine`, `VocalScoreConverter`, `tunner_transcribe_wav` y `tunner_vocal_wav_to_score`.
- **REQ-04:** `LiveTranscriptionEngine.processPitchFrame` debe aceptar `isOnset` y `energyRms` opcionales para dividir notas repetidas en tiempo real.
- **REQ-05:** Transitorios aislados de ruido menores a $50\text{ ms}$ deben seguir siendo filtrados.

### 3.2 Casos de Borde y Condiciones de Error
- **Silencio / Noise Gate:** Frames con $E[k] \le 2 \cdot \text{silenceRms}$ no disparan onsets de flujo espectral.
- **Periodo Refractario:** Onsets separados por menos de $45\text{ ms}$ se fusionan para evitar disparos múltiples en un mismo ataque.
- **Señal corta (< ventana):** Retorna un compás válido con silencio completo sin excepciones.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `lib/features/transcription/domain/onset_detector.dart`: `OnsetDetector`, `OnsetDetectionConfig`, `OnsetFrameMetrics`, `OnsetDetectionResult` (Pure Dart, reutiliza `Radix2FftEngine`).
- `lib/features/transcription/domain/unified_transcription_pipeline.dart`: `UnifiedTranscriptionPipeline`, `UnifiedTranscriptionResult`, `TranscriptionFrameInput`, `TranscriptionSegment`.
- `lib/features/transcription/domain/audio_to_score_transcription_engine.dart`: delega análisis, segmentación con onsets y cuantización en `UnifiedTranscriptionPipeline`.
- `lib/features/transcription/domain/live_transcription_engine.dart`: incorpora soporte de re-articulación por `isOnset` y `energyRms` (energy drop).
- `lib/features/vocal_autotune/domain/vocal_score_converter.dart`: unifica `convertTrackToScore` y `convertWavBytesToScore` sobre `UnifiedTranscriptionPipeline`.

### 4.2 Capa de Infraestructura / MCP
- `lib/mcp/modules/importers_omr_mcp_module.dart`: `tunner_transcribe_wav` usa `AudioToScoreTranscriptionEngine` respaldado por `UnifiedTranscriptionPipeline` con parámetros canónicos unificados.
- `lib/mcp/modules/autotune_metronome_mcp_module.dart`: `tunner_vocal_wav_to_score` usa `VocalScoreConverter.convertWavBytesToScore` respaldado por `UnifiedTranscriptionPipeline`, garantizando paridad exacta con `tunner_transcribe_wav`.

---

## 5. Criterios de Rendimiento y Benchmarking
- **Complejidad FFT:** $O(N_{\text{fft}} \log N_{\text{fft}})$ por frame con buffers preasignados en `Radix2FftEngine`.
- **Memoria:** Sin asignaciones cuadráticas en bucles internos; reutilización de buffers de magnitud espectral.

---

## 6. Plan de Pruebas y Validación (QA)
- [x] Test de reproducción de defecto en `test/features/transcription/a2_us_7_1_onset_detection_rearticulation_test.dart`.
- [x] Regresión completa en `test/features/transcription/`, `test/features/vocal_autotune/vocal_score_converter_test.dart`, `test/mcp/modules/mcp_notation_modules_test.dart`.
- [x] Análisis estático `flutter analyze --no-pub` con 0 errores.

---

## 7. Referencias Técnicas y Bibliografía
1. *Bello, J. P., et al. (2005). "A Tutorial on Onset Detection in Music Signals." IEEE Transactions on Speech and Audio Processing.*
2. *McLeod, P., & Wyvill, G. (2005). "A Smarter Way to Find Pitch." ICMC.*
3. *Especificación interna de `Radix2FftEngine` (`lib/core/audio/domain/radix2_fft_engine.dart`).*
