# Caso de Uso 251: Tararear o Cantar y Obtener Partitura con Estimación de Tempo, Tonalidad y Confianza

- **ID:** `UC-251`
- **Historia Relacionada:** `A2-US-7.4 (#371) [S1]`
- **Actores:** Músico / Estudiante (Usuario), Agente IA (Cliente MCP), Motor de Transcripción Unificado (`UnifiedTranscriptionPipeline`), Sesión de Partitura (`ScoreSession`).

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart LR
    User(["Músico / Estudiante"])
    Agent(["Agente IA (MCP Client)"])

    subgraph Tunner["Tunner Audio-to-Score & MCP"]
        UC1["Grabar / Proveer Audio (Tarareo, Voz, Silbido, Instrumento)"]
        UC2["Transcribir Audio (tunner_transcribe_audio)"]
        UC3["Estimar Tempo (IOI) y Tonalidad (Krumhansl-Schmuckler)"]
        UC4["Calcular Confianza por Nota y Tramos Dudosos"]
        UC5["Confirmar Tramos Dudosos y Editar ScoreSession"]
    end

    User --> UC1
    User --> UC5
    Agent --> UC2
    UC2 --> UC3
    UC2 --> UC4
    UC4 --> UC5
```

---

## 2. Diagrama de Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario
    actor A as Agente IA
    participant M as ImportersOmrMcpModule
    participant P as UnifiedTranscriptionPipeline
    participant S as ScoreSession

    U->>A: "Tarareé una melodía en audio.wav, sácala en partitura"
    A->>M: tools/call tunner_transcribe_audio(wavPath, mode="hum")
    M->>M: Valida ruta (WorkspacePathGuard) y decodifica WAV
    M->>P: transcribeWavBytes(wavBytes, mode=hum, bpm=null)
    P->>P: Aplica perfil hum (65-750 Hz, clarity>=0.35)
    P->>P: Detecta onsets (OnsetDetector) y pitch MPM
    P->>P: Estima BPM desde IOI si bpm == null
    P->>P: Estima tonalidad (Krumhansl-Schmuckler ponderado por duración)
    P->>P: Calcula confianza [0..1] por nota y extrae uncertainSpans
    P->>P: Cuantiza a HierarchicalScore (PPQ=960)
    P-->>M: UnifiedTranscriptionResult
    M->>S: setActiveScore(score)
    M-->>A: JSON (estimatedBpm, estimatedKey, notes, uncertainSpans, score)
    alt Existen tramos dudosos (uncertainSpans no vacío)
        A->>U: "Detecté 92 BPM en La menor. ¿Confirmas la nota en 1.2s-1.4s?"
        U->>A: "Sí, es Do5"
        A->>S: Corrige nota en ScoreSession
    else Todas las notas con alta confianza
        A->>U: "Partitura lista en 92 BPM (La menor) cargada en sesión."
    end
```

---

## 3. Especificación del Caso de Uso

### 3.1 Precondiciones
1. Existe un archivo WAV válido dentro del workspace (`wavPath`) o un buffer WAV codificado en Base64 (`wavBase64`).
2. El servidor MCP está inicializado con el toolset por defecto (`all`) o el toolset de composición (`composition`).

### 3.2 Flujo Principal
1. El usuario proporciona una grabación de voz, tarareo (`hum`), silbido (`whistle`) o instrumento (`instrument`).
2. El agente invoca `tunner_transcribe_audio` indicando el `mode` apropiado y omitiendo `bpm` para habilitar la estimación automática.
3. El pipeline aplica el perfil acústico correspondiente (`TranscriptionSourceMode`), detecta onsets y extrae el contorno de frecuencia fundamental mediante MPM.
4. El pipeline estima el tempo (`estimatedBpm`) a partir de los intervalos inter-onset (IOI) y los inicios de segmentos con tono.
5. El pipeline estima la tonalidad (`estimatedKey`) correlacionando el histograma cromático ponderado por duración con los 24 perfiles tonales de Krumhansl-Schmuckler.
6. Cada nota segmentada recibe un puntaje de confianza `confidence` en `[0.0, 1.0]`. Aquellas por debajo del umbral del perfil se listan en `uncertainSpans`.
7. La partitura cuantizada (`HierarchicalScore`, PPQ 960) se carga en `ScoreSession` y se retorna al agente junto con el resumen analítico.

### 3.3 Flujos Alternativos y de Error
- **A1 (BPM forzado):** Si el usuario o agente especifica `bpm`, la cuantización respeta ese valor explícito en `score.baseBpm`, manteniendo `estimatedBpm` disponible como referencia analítica.
- **A2 (Tramos dudosos presentes):** Si `uncertainSpans` contiene elementos, el agente presenta los intervalos temporales y notas candidatas al usuario para su confirmación antes de exportar.
- **E1 (Audio silencioso o fuera de banda):** Si no se detectan notas dentro del rango de frecuencias del perfil elegido, `tunner_transcribe_audio` retorna un error descriptivo sin corromper `ScoreSession`.
- **E2 (WAV inválido o ruta fuera del workspace):** Se rechaza con error MCP explícito (`WorkspacePathGuard` o `OfflineWavDecoder.validateStrict`).

### 3.4 Postcondiciones
1. `ScoreSession` contiene el `HierarchicalScore` resultante listo para edición, validación, armonización o exportación.
2. El agente dispone de `estimatedBpm`, `estimatedKey`, `averageConfidence`, `notes` y `uncertainSpans`.
