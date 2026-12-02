# UC-220: Analizar acordes, croma y espectro en el Isolate DSP con FFT unica

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-220-DSP-ISOLATE-CHORD-CHROMA-FFT`
- **Nombre Canonico:** Calcular espectro FFT, vector croma, acordes polifonicos y armonicos en el Isolate DSP
- **Fase Asociada:** Fase P1 (Auditoria v2, A2-US-1.5 / Issue #314)
- **Actor Principal:** Musico / Productor / Estudiante
- **Actores Secundarios:** Motor de captura PCM, Isolate DSP (`PitchAnalysisPipeline`), `AcousticTelemetryBus`, Modales de Acordes y Espectrograma
- **Estado:** Approved

---

## 1. Descripcion Breve y Proposito

Cuando el usuario activa el reconocedor de acordes o visualiza el espectrograma de armonicos y el visualizador polifonico durante la escucha en vivo, todo el procesamiento matematico (ventana Hann precalculada, FFT radix-2 unica de tamano >= 4096, extraccion de croma, reconocimiento de acorde con desambiguacion por bajo y serie armonica H1-H8) se ejecuta exclusivamente dentro del Isolate DSP utilizando la frecuencia de muestreo efectiva real. La interfaz de usuario recibe los resultados ya calculados a traves de `AcousticTelemetryBus` sin ejecutar DFT en el hilo principal ni recalcular por hop.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Musico))
    Worker((Isolate DSP))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC1(["UC-220: Analizar acordes y croma en DSP Isolate"])
        FFT(["Ejecutar FFT unica >= 4096 con Hann precalculado"])
        Chroma(["Extraer cromagrama y voces polifonicas"])
        Chord(["Clasificar acorde con desempate por bajo"])
        Harm(["Extraer serie armonica H1-H8 y THD"])
        UI(["Publicar resultados en AcousticTelemetryBus"])
    end
    Actor --> UC1
    Worker --> FFT
    UC1 --> FFT
    FFT --> Chroma
    Chroma --> Chord
    FFT --> Harm
    Chord --> UI
    Harm --> UI
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El servicio de captura `PitchDetectorService` inicio el worker DSP con la frecuencia de muestreo efectiva vigente (`44100`, `48000`, `96000` o `16000 Hz`).
2. El usuario activo el reconocimiento de acordes o abrio el modal de espectrograma / visualizador polifonico.

### 3.2 Postcondiciones
1. El reconocimiento de acordes y cromagrama se calcula con ventana >= 4096 y una sola FFT reutilizada por hop, sin asignaciones de tablas o listas en regimen estacionario.
2. El Isolate de UI recibe `DspSpectralAnalysisFrame` y actualiza `AcousticTelemetryBus` sin ejecutar DFT sobre muestras crudas en `onAudioWindowCaptured` ni en `build()`.
3. El espectrograma y el visualizador polifonico reflejan la frecuencia de muestreo efectiva real de captura.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Musico
    participant VM as TunerViewModel
    participant PD as PitchDetectorService
    participant W as Isolate DSP (PitchAnalysisPipeline)
    participant Bus as AcousticTelemetryBus
    participant UI as Spectrogram / Voicing UI

    U->>VM: Activa microfono y analizador de acordes
    VM->>PD: setChordRecognitionEnabled(true) y setReferencePitch(a4Ref)
    PD->>W: Mensajes de configuracion + sampleRate efectivo
    loop Cada bloque PCM16
        PD->>W: TransferableTypedData (PCM16)
        W->>W: Decodifica + MPM pitch + Radix2FftEngine (>=4096, Hann precalculado)
        W->>W: Extrae croma, voces, acorde (con bajo) y H1-H8 en una sola FFT
        W-->>PD: pitch/rms/clarity + DspSpectralAnalysisFrame
        PD-->>VM: onSpectralAnalysis(frame)
        VM->>Bus: publishChord(...) y publishSpectrum(...) sin notifyListeners()
        Bus-->>UI: ValueListenableBuilder renderiza acorde, croma y H1-H8
    end
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. El usuario inicia la escucha de audio y habilita el analizador de acordes o abre el espectrograma.
2. `TunerViewModel` sincroniza el estado de reconocimiento de acordes y la afinacion de referencia `A4` hacia `PitchDetectorService`, quien lo propaga al worker DSP.
3. En cada bloque de captura, el worker acumula muestras en la ventana deslizante ($\ge 4096$ muestras) y ejecuta una sola `Radix2FftEngine` usando ventana Hann y tablas trigonometricas precalculadas.
4. A partir del mismo espectro de magnitudes se calculan: vector croma normalizado de 12 clases, voces polifonicas y acorde (con desambiguacion por nota mas grave), y la serie armonica H1-H8 cuando existe fundamental valida.
5. `PitchDetectorService` entrega `DspSpectralAnalysisFrame` al `TunerViewModel`, que actualiza sus canales `chord` y `spectrum` en `AcousticTelemetryBus`.
6. `ChordAnalyzerModal`, `HarmonicSpectrogramModal` y `PolyphonicLiveVoicingWidget` consumen directamente las instantaneas de `AcousticTelemetryBus` a tasa de vsync.

---

## 6. Flujos Alternativos y de Error

- **FA-01 (Silencio / debajo del Noise Gate):** Cuando el RMS del bloque esta debajo del umbral del noise gate, el pipeline omite la FFT de acordes y reinicia la histeresis temporal para no emitir falsos acordes.
- **FA-02 (Datos sin frame espectral previo en pruebas o fuentes externas):** Si existe `latestAudioSamples` con tono valido pero aun no llego un `TimbreAnalysisResult` del worker, `HarmonicSpectrogramModal` / `TunerViewModel` dispara `HarmonicSeriesAnalyzer.analyzeAsync` en un Isolate secundario con la frecuencia de muestreo efectiva real, manteniendo el hilo de UI libre de DFT sincrona.
- **FE-01 (Cambio de frecuencia de muestreo o reinicio del worker):** Ante un cambio de `sampleRate` o caida del Isolate DSP, `PitchDetectorService` reenvia la frecuencia efectiva, el perfil de calibracion, `a4Ref` y el estado de `chordRecognitionEnabled` al nuevo worker antes de procesar los siguientes bloques.
