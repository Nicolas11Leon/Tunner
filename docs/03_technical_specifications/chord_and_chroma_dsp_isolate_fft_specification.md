# Especificacion Tecnica: Analisis de Acordes, Croma y Espectro en Isolate DSP mediante FFT Unica (A2-US-1.5)

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIO-2026-110`
- **Titulo Oficial:** Analisis de Acordes, Croma y Espectro en Isolate DSP con Ventana >= 4096 y FFT Unica Reutilizada
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-01`
- **Ultima Modificacion:** `2026-12-01`
- **Fase Asociada:** `Fase P1 (Auditoria v2, A2-US-1.5 / Issue #314)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion resuelve los hallazgos criticos `UI-03`, `DSP-07` y `DSP-22` de la Auditoria Forense Integral v2. Anteriormente, el analisis polifonico de acordes, el vector croma y la serie armonica del espectrograma ejecutaban multiples Transformadas Discretas de Fourier (DFT) de fuerza bruta (45 notas x 4096 muestras mas 88 bins MIDI x 4096 muestras por hop, alrededor de 70 millones de llamadas trigonometricas por segundo) directamente en el Isolate de UI, utilizando ventanas recortadas a 1024 muestras y frecuencias de muestreo fijadas a `44100.0 Hz`.

La solucion traslada todo el computo espectral, cromagrama, descomposicion multitonal, reconocimiento de acordes y serie armonica H1-H8 al Isolate DSP (`PitchDetectorService` / `PitchAnalysisPipeline`), empleando una unica FFT radix-2 preasignada con ventana >= 4096 (`4096` para `fs <= 48000 Hz`, `8192` para `96000 Hz`), ventana Hann precalculada, tablas de twiddle precalculadas y propagacion del `sampleRate` efectivo de captura. La capa de presentacion consume unicamente resultados precalculados a traves de `AcousticTelemetryBus` o `HarmonicSeriesAnalyzer.analyzeAsync`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema

1. **Bloqueo del Isolate de UI (`UI-03`):** `TunerViewModel` invocaba `processChordSamples(window)` desde `onAudioWindowCaptured`, ejecutando dos DFT completas por hop en el hilo de interfaz. Adicionalmente, `HarmonicSpectrogramModal.build()` y `PolyphonicLiveVoicingWidget` invocaban `HarmonicSeriesAnalyzer.analyze()` de forma sincrona durante `build()`.
2. **Resolucion espectral insuficiente (`DSP-07`):** La ventana de telemetria enviada a la UI estaba limitada a $N = 1024$ muestras (`TunerDspConstants.telemetryWindowSamples`). Con $f_s = 44100\text{ Hz}$ y $N = 1024$, el espaciamiento por bin es $\Delta f = 43.07\text{ Hz}$ y el ancho del lobulo principal de Hann es $4 \cdot \Delta f = 172.27\text{ Hz}$, mayor que la separacion entre semitonos centrales ($C_4\text{--}C\#_4 = 15.55\text{ Hz}$). Esto provoca fugas espectrales severas que clasifican un acorde de Do mayor (`C4-E4-G4`) como `C#dim`.
3. **Desajuste de frecuencia de muestreo (`DSP-22`):** Tanto `ChromaVectorCalculator` como `PolyphonicMultiToneDetector`, `TunerViewModel` y `HarmonicSpectrogramModal` asumian `44100.0 Hz` o consultaban `matrix.sampleRate` en lugar del `effectiveSampleRate` real del flujo de captura. Asumir $44100\text{ Hz}$ cuando el hardware entrega $48000\text{ Hz}$ desplaza todas las frecuencias en:
   $$\Delta_{\text{cents}} = 1200 \cdot \log_2\left(\frac{44100}{48000}\right) = -146.7\text{ cents}$$
4. **Vocabulario y desambiguacion de raiz en acordes:** El catalogo `ChordQuality` carecia de plantillas para septima disminuida (`dim7`) y semidisminuido (`m7b5`), y la similitud de coseno pura sobre 12 clases cromaticas no desambiguaba acordes simetricos (`aug`, `dim7`) ni equivalentes enarmónicos de clase (`sus2`/`sus4`).

### 2.2 Fundamento Teorico / Matematico

1. **Resolucion FFT minima (`N >= 4096`):**
   $$N_{\text{FFT}}(f_s) = \max\left(4096,\; \text{analysisWindowSamples}(f_s)\right)$$
   - A $44100\text{ Hz}$: $N_{\text{FFT}} = 4096$, $\Delta f = 10.77\text{ Hz}$.
   - A $48000\text{ Hz}$: $N_{\text{FFT}} = 4096$, $\Delta f = 11.72\text{ Hz}$.
   - A $96000\text{ Hz}$: $N_{\text{FFT}} = 8192$, $\Delta f = 11.72\text{ Hz}$.
   - A $16000\text{ Hz}$: $N_{\text{FFT}} = 4096$, $\Delta f = 3.91\text{ Hz}$.
2. **Ventana de Hann simetrica y ganancia coherente:**
   $$w[n] = \frac{1}{2}\left(1 - \cos\left(\frac{2\pi n}{L - 1}\right)\right), \quad S_w = \sum_{n=0}^{L-1} w[n]$$
   La magnitud calibrada del bin $k \in [1, N_{\text{FFT}}/2 - 1]$ es:
   $$M[k] = \frac{2}{S_w}\sqrt{\text{Re}[k]^2 + \text{Im}[k]^2}$$
3. **Interpolacion parabolica logaritmica y correccion de lobulo:**
   Para cada maximo local $k$ ($M[k] > M[k-1]$ y $M[k] \ge M[k+1]$):
   $$\delta = \frac{1}{2} \frac{\ln M[k-1] - \ln M[k+1]}{\ln M[k-1] - 2\ln M[k] + \ln M[k+1]} \in [-0.5, 0.5]$$
   $$\hat{f} = (k + \delta) \cdot \frac{f_s}{N_{\text{FFT}}}, \qquad \hat{A} = \frac{M[k]}{W_{\text{Hann}}(\delta)}$$
   donde $W_{\text{Hann}}(\delta) = \frac{\sin(\pi \delta)}{\pi \delta (1 - \delta^2)}$ para $|\delta| \ge 10^{-6}$ y $1.0$ en otro caso.
4. **Proyeccion MIDI y Croma:**
   $$m(\hat{f}) = 69 + 12 \cdot \log_2\left(\frac{\hat{f}}{f_{A_4}}\right)$$
   Cada pico dentro de $\pm 0.48$ semitonos contribuye a `midiMagnitudes[round(m)]` y al vector de 12 clases cromaticas tras normalizacion L2.
5. **Desambiguacion de raiz por nota del bajo:**
   Para desambiguar acordes simetricos (`aug`, `dim7`) y pares `sus2`/`sus4` sin afectar inversiones reales (cuya similitud de coseno difiere en $\ge 0.13$), se aplica un sesgo de desempate $\beta = +0.06$ a la puntuacion de seleccion cuando la clase del bajo detectado coincide con la raiz de la plantilla, conservando la similitud de coseno pura como `confidence`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** `Radix2FftEngine` en `lib/core/audio/domain/radix2_fft_engine.dart` precalcula una unica vez por tamano $N_{\text{FFT}}$ la permutacion bit-reversal, las tablas de seno/coseno (`cosTable`, `sinTable`) y las ventanas Hann (`hannWindow`, `hannSum`), reutilizando buffers scratch `Float64List` sin reservas en regimen estacionario.
- **REQ-02:** `PitchAnalysisPipeline` ejecuta una unica FFT por hop (cuando el reconocimiento de acordes esta activo o se confirma un tono fundamental) sobre ventana $\ge 4096$ con el `sampleRate` efectivo vigente y `a4Ref` configurado.
- **REQ-03:** `ChromaVectorCalculator` y `PolyphonicMultiToneDetector` reutilizan el espectro de magnitudes de `Radix2FftEngine` sin ejecutar bucles DFT $O(K \cdot N)$ por nota MIDI.
- **REQ-04:** `ChordQuality` incluye `diminished7` (`dim7`, `[0, 3, 6, 9]`) y `halfDiminished7` (`m7b5`, `[0, 3, 6, 10]`); `PolyphonicChordRecognizer` aplica desempate por bajo cuando esta disponible.
- **REQ-05:** `PitchDetectorService` entrega los resultados precalculados (`DspSpectralAnalysisFrame`) al `TunerViewModel` via `onSpectralAnalysis`, publicandolos en `AcousticTelemetryBus` (`chord` y `spectrum`) sin ejecutar DFT/FFT ni `notifyListeners()` en el Isolate de UI.
- **REQ-06:** `HarmonicSpectrogramModal` y `PolyphonicLiveVoicingWidget` consumen exclusivamente resultados precalculados desde `AcousticTelemetryBus` (o `HarmonicSeriesAnalyzer.analyzeAsync` fuera del hilo UI si llegan muestras sin frame espectral previo), con el `sampleRate` efectivo real.

### 3.2 Casos de Borde y Condiciones de Error

- **Silencio / Noise Gate:** Si el RMS es inferior al umbral del noise gate, se omite el calculo FFT de acordes y se reinicia el historial temporal del reconocedor sin asignar memoria.
- **Entradas cortas (`< 4096` muestras en llamadas unitarias directas):** Se aplica ventana Hann de longitud `analysisLength` y zero-padding hasta `N_FFT = 4096`.
- **Cambio de `sampleRate` en vuelo:** Al cambiar la frecuencia efectiva en `PitchAnalysisPipeline.setSampleRate`, se reajusta `spectralWindowSize` ($\ge 4096$) y se reinicializa el motor FFT una sola vez.

---

## 4. Diseño Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)

- `lib/core/audio/domain/radix2_fft_engine.dart`: motor FFT radix-2 puro en Dart con tablas trigonometricas, bit-reversal y cache de ventanas Hann precalculadas.
- `lib/features/chord_analyzer/domain/chord_entity.dart`: adicion de `ChordQuality.diminished7` y `ChordQuality.halfDiminished7`.
- `lib/features/chord_analyzer/domain/chroma_vector_calculator.dart`: calculo desde espectro FFT (`calculateFromMagnitudeSpectrum`) y desde muestras usando `Radix2FftEngine` con ventana Hann precalculada y reporte de clase del bajo.
- `lib/features/chord_analyzer/domain/polyphonic_chord_recognizer.dart`: soporte para `bassPitchClass` opcional en `identifyFromChroma`, `identifyFromMidiMagnitudes` e `identifyFromSamples`.
- `lib/features/chord_analyzer/domain/polyphonic_multitone_detector.dart`: deteccion basada en espectro FFT unico (`detectFromMagnitudeSpectrum` y `detectFromSamples` sin DFT doble).
- `lib/features/acoustic_lab/domain/harmonic_series_analyzer.dart`: `analyzeFromMagnitudeSpectrum` para extraer H1-H8, centroide y THD directamente del espectro FFT del worker.
- `lib/features/tuner/domain/pitch_analysis_pipeline.dart`, `tuner_dsp_constants.dart`, `i_pitch_detector_service.dart`: integracion de la FFT unica, `DspSpectralAnalysisFrame` y propagacion de `a4Ref` / `chordRecognitionEnabled`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

- `lib/features/tuner/data/pitch_detector_service.dart`: traduccion de `PitchPipelineOutput` a mensajes del Isolate DSP hacia `onSpectralAnalysis` y reenvio de configuracion (`chordRecognitionEnabled`, `referencePitch`) al worker incluyendo reinicios por caida.

### 4.3 Capa de Presentacion (Presentation Layer)

- `lib/features/tuner/presentation/acoustic_telemetry_bus.dart`: adicion de `timbreAnalysis` a `AcousticSpectrumTelemetry`.
- `lib/features/tuner/presentation/tuner_viewmodel.dart`: consumo de `onSpectralAnalysis` para actualizar `recognizedChord`, `activeChromaVector`, `polyphonicAnalysisResult`, `activeTimbreAnalysis` y publicar en `telemetryBus` sin recomputacion DFT en UI ni `notifyListeners()` en callbacks de audio.
- `lib/features/acoustic_lab/presentation/harmonic_spectrogram_modal.dart` y `lib/features/chord_analyzer/presentation/polyphonic_live_voicing_widget.dart` y `chord_analyzer_modal.dart`: suscripcion reactiva a `telemetryBus` y respaldo asincrono con `analyzeAsync`, eliminando llamadas sincronas a `HarmonicSeriesAnalyzer.analyze()` en `build()`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad por hop:** Reduccion de $O((45 + 88) \cdot N)$ llamadas `cos`/`sin` en Isolate UI a $O(N \log_2 N)$ sumas y multiplicaciones sobre tablas precalculadas dentro del Isolate DSP (~250x menos costo trigonometrico; 0 llamadas `cos`/`sin` por hop en FFT).
- **Memoria en regimen estacionario:** Cero asignaciones $O(N)$ por hop en `PitchAnalysisPipeline` y `Radix2FftEngine`.
- **Precision en corpus:** $\ge 95\%$ en triadas y septimas en posicion fundamental (objetivo 24/24 en el corpus canonico sin skips).

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Test de reproduccion del defecto: C mayor con ventana >= 4096 se clasifica como `C` (no `C#dim`), verificando tamano de ventana, `sampleRate` real (44.1/48/96 kHz) y cero recomputacion pesada en el hilo UI.
- [x] Corpus de acordes (`test/golden_acoustic/chord_recognition_corpus_24_test.dart` y `test/golden_acoustic/chord_truth_corpus_test.dart`) sin skips artificiales y con precision >= 95%.
- [x] Verificacion de reutilizacion de buffers (`identical`) en `Radix2FftEngine` y `PitchAnalysisPipeline`.
- [x] `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-pub` y suites completas en verde incluyendo `test/core/architecture/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Cooley, J. W., & Tukey, J. W. (1965). An algorithm for the machine calculation of complex Fourier series.*
2. *Harris, F. J. (1978). On the use of windows for harmonic analysis with the discrete Fourier transform. Proceedings of the IEEE.*
3. *Auditoria Forense Integral v2 (`docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md`) - Hallazgos UI-03, DSP-07, DSP-22.*
