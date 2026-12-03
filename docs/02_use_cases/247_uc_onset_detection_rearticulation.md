# UC-247: Detección de Onsets y Segmentación con Re-articulación

## Metadatos
- **ID:** `UC-247`
- **Historia Asociada:** `A2-US-7.1 (#368) [S1]` (`MCP-19`)
- **Módulo:** Transcripción de Audio y Conversión Vocal (`lib/features/transcription/`, `lib/features/vocal_autotune/`, `lib/mcp/`)
- **Estado:** Aprobado

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Actor["Músico / Agente MCP"]
    UC1(["UC-247.1: Detectar onsets por Spectral Flux + Caída de Energía"])
    UC2(["UC-247.2: Segmentar notas repetidas con re-articulación"])
    UC3(["UC-247.3: Transcribir WAV vía pipeline unificado (tunner_transcribe_wav / vocal_wav_to_score)"])
    UC4(["UC-247.4: Segmentar frames en tiempo real con señal de onset (LiveTranscriptionEngine)"])

    Actor --> UC1
    Actor --> UC2
    Actor --> UC3
    Actor --> UC4
    UC3 --> UC1
    UC3 --> UC2
```

---

## 2. Diagrama de Secuencia / Flujo

```mermaid
sequenceDiagram
    participant Caller as MCP / Controller
    participant Pipeline as UnifiedTranscriptionPipeline
    participant Onset as OnsetDetector (Spectral Flux + Energy Drop)
    participant MPM as McleodPitchMethod
    participant Quant as RhythmicQuantizer

    Caller->>Pipeline: transcribeWavBytes(wavBytes, bpm, timeSignature)
    Pipeline->>Onset: detectFromSamples(samples, sampleRate)
    Onset-->>Pipeline: OnsetDetectionResult (onsetTimesMs, rmsEnergy, spectralFlux)
    Pipeline->>MPM: estimatePitch(window, sampleRate) por frame
    MPM-->>Pipeline: frames con pitchHz, clarity, midiNumber, rms
    Pipeline->>Pipeline: segmentFramesWithOnsets(frames, onsets)
    Note right of Pipeline: Divide segmentos en cada cambio de nota<br/>O en cada onset de re-articulación (ej. C4 -> C4)
    Pipeline->>Quant: quantizeSegmentsToMeasures(segments, bpm, timeSignature)
    Quant-->>Caller: HierarchicalScore unificado
```

---

## 3. Especificación del Caso de Uso

### 3.1 Precondiciones
1. Se dispone de un buffer WAV PCM/IEEE-Float válido (`tunner_transcribe_wav`, `tunner_vocal_wav_to_score`, `AudioToScoreTranscriptionEngine`) o de una secuencia temporal de frames de tono con métricas de energía/onset (`LiveTranscriptionEngine`, `VocalScoreConverter`).
2. El tempo (`bpm`) y compás (`TimeSignature`) son válidos (`bpm >= 20`, compás estándar).

### 3.2 Postcondiciones
1. Dos o más notas repetidas de la misma altura articuladas consecutivamente (p. ej. `Do4 -> Do4 -> Do4`) producen notas individuales separadas en la partitura resultante, sin fusionarse en una sola nota larga.
2. Las notas cortas pero audibles ($\ge 50\text{ ms}$) no se pierden por filtrado agresivo de micro-segmentos.
3. `tunner_transcribe_wav` y `tunner_vocal_wav_to_score` producen resultados consistentes sobre el mismo archivo WAV al delegar en el mismo pipeline unificado.

### 3.3 Flujo Principal
1. El sistema decodifica el audio a muestras monofónicas `Float64List` normalizadas en `[-1.0, 1.0]`.
2. `OnsetDetector` calcula por ventana deslizante la energía RMS y el *Spectral Flux* rectificado de media onda mediante `Radix2FftEngine`.
3. `OnsetDetector` marca onsets ante picos adaptativos de *Spectral Flux* o caídas de energía seguidas de re-ataque, respetando un periodo refractario mínimo (`minOnsetIntervalMs = 45 ms`).
4. El estimador MPM extrae la frecuencia fundamental y claridad por ventana.
5. El segmentador unificado divide un segmento continuo cuando cambia la altura MIDI, cuando hay un silencio, o cuando existe un onset de re-articulación dentro de la misma nota.
6. `RhythmicQuantizer` proyecta las duraciones a figuras musicales canónicas y construye la lista de `MeasureEntity`.

### 3.4 Flujos Alternativos y de Error
- **A1 (Silencio total o buffer vacío):** Retorna un compás único con silencio completo.
- **A2 (Transitorios de ruido < 50 ms aislados):** Se descartan para evitar notas espurias por clics o consonantes aisladas.
- **E1 (WAV truncado o inválido):** El decodificador estricto lanza `FormatException` reportado limpiamente por la capa MCP/aplicación.
