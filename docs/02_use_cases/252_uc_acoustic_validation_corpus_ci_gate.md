# Use Case 252: Acoustic Validation Corpus & CI Gate

- **ID del Caso de Uso:** `UC-TRANS-252`
- **Título:** Ejecución del Corpus de Validación Acústica y Verificación de CI Gate
- **Fase:** Fase 7 (A2-US-7.6)

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart LR
    CI[CI Pipeline / Test Suite] -->|Ejecuta| Corpus[Acoustic Validation Corpus (30 casos)]
    Corpus -->|Sintetiza PCM| Pipeline[UnifiedTranscriptionPipeline]
    Pipeline -->|Devuelve Notas y Onsets| Metrics[Calculador de Métricas (F1 & Pitch Accuracy)]
    Metrics -->|Comprueba F1 >= 0.90 y Pitch >= 95%| Gate{CI Gate}
    Gate -->|Pasa| Success[Build OK]
    Gate -->|Falla| Fail[Error de Regresión Acústica]
```

## 2. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Test as Test Suite (A2-US-7.6)
    participant Gen as Corpus Generator (20 Synths + 10 Hums)
    participant Pipe as UnifiedTranscriptionPipeline
    participant Metric as Metrics Evaluator

    Test->>Gen: Solicitar caso de prueba i (1..30)
    Gen->>Gen: Generar PCM16 con armónicos / ADSR / vibrato / ruido
    Gen->>Pipe: transcribeWavBytes(wavBytes, mode)
    Pipe-->>Metric: UnifiedTranscriptionResult (segmentos, onsets, BPM)
    Metric->>Metric: Calcular Onset F1 y Pitch Accuracy vs Ground Truth
    Metric-->>Test: Métricas objetivas (F1, Pitch %, Duración %)
    Test->>Test: expect(onsetF1, greaterThanOrEqualTo(0.90))
    Test->>Test: expect(pitchAccuracy, greaterThanOrEqualTo(0.95))
```

## 3. Precondiciones y Postcondiciones
- **Precondiciones:** Pipeline de transcripción y detectores de onset/pitch operativos.
- **Postcondiciones:** Métricas calculadas y validadas contra los umbrales estrictos de CI.
