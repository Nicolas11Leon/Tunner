# Use Case Specification: UC-250-LONG-FILE-FIR-TRANSCRIPTION

- **ID del Caso de Uso:** `UC-250-LONG-FILE-FIR-TRANSCRIPTION`
- **Nombre Canónico:** `Transcripción de archivos largos en isolate con filtrado FIR y propagación de a4Ref`
- **Fase Asociada:** `Fase 2 (Audio DSP & Transcripción)`
- **Actor Principal:** `Músico / Estudiante / Motor de Partituras`
- **Actores Secundarios:** `Isolate, Pipeline de Transcripción Unificado, Codec WAV RIFF`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Permite la transcripción offline determinista y sin pérdida de archivos de audio extensos (canciones de 3 a 10 minutos o más) en antecedentes de Isolates de Dart. Elimina el truncamiento previo causado por `maxAnalysisFrames`, incorpora un filtro FIR anti-aliasing antes del diezmado, respeta el padding RIFF en chunks impares con validación estricta del chunk `data`, y propaga el estándar de afinación `a4Ref` (por ejemplo, 432 Hz o 440 Hz) en toda la cadena de análisis acústico y MCP.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Músico / Sistema MCP))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC250(["UC-250: Transcripción Archivos Largos con FIR y a4Ref"])
        Decoder(["CanonicalWavCodec / OfflineWavDecoder"])
        Pipeline(["UnifiedTranscriptionPipeline"])
        Analyzer(["OfflinePitchContourAnalyzer"])
    end
    Actor --> UC250
    UC250 --> Decoder
    UC250 --> Pipeline
    UC250 --> Analyzer
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El archivo WAV de entrada está disponible en búfer binario o ruta local.
2. La frecuencia de muestreo y profundidad de bits son válidas (PCM 16/24-bit o IEEE Float 32-bit).

### 3.2 Postcondiciones
1. Se procesa el 100% de los frames del archivo de audio con salto fijo sin saltos arbitrarios de 75%.
2. Se genera un `HierarchicalScore` completo y preciso.
3. Se propagan correctamente las frecuencias de referencia `a4Ref`.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario / MCP Client
    participant Facade as TunnerHeadlessFacade / Engine
    participant Codec as CanonicalWavDecoder
    participant Pipeline as UnifiedTranscriptionPipeline
    participant MPM as McleodPitchMethod

    U->>Facade: transcribeAudioFile(audioBytes, a4Ref: 432.0)
    Facade->>Codec: decode(audioBytes) (Valida Padding RIFF & Chunk Data)
    Codec-->>Facade: DecodedWavAudio
    Facade->>Pipeline: transcribeSamples(samples, sampleRate, a4Ref)
    Pipeline->>Pipeline: Aplicación Filtro FIR anti-aliasing antes de decimar
    Pipeline->>MPM: estimatePitch(mpmWindow) con hop fijo
    MPM-->>Pipeline: Detecciones de Tono (con a4Ref aplicado)
    Pipeline-->>Facade: UnifiedTranscriptionResult (HierarchicalScore)
    Facade-->>U: Retorna Partitura Vectorial SMuFL
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. **Paso 1:** El usuario solicita la transcripción de un archivo de audio largo suministrando bytes WAV y parámetro opcional `a4Ref`.
2. **Paso 2:** El decodificador valida la cabecera RIFF/WAVE, el padding en chunks de tamaño impar y la existencia obligatoria del chunk `data`.
3. **Paso 3:** El pipeline unificado analiza las muestras completas mediante salto fijo sin truncar por `maxAnalysisFrames`.
4. **Paso 4:** Se aplica un filtro FIR pasa-bajos anti-aliasing antes de cualquier diezmado temporal.
5. **Paso 5:** Se extraen notas y afinaciones utilizando la referencia `a4Ref` configurada.

---

## 6. Flujos Alternativos y Excepciones

### Flujo de Excepción E1: Falta de Chunk Data o Padding Inconsistente
- Si el archivo WAV carece del chunk `data` o está truncado, el parser lanza una `FormatException` explícita y controlada.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Cobertura Temporal:** 100% de las muestras analizadas (cero pérdida del 75% final).
- **Alineación Acústica:** Propagación exacta de `a4Ref` en centavos y notas.
- **Rendimiento:** Ejecución optimizada en Isolates y bucles eficientes sin busy-waiting.
