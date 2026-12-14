# Caso de Uso 290: Cargar y reproducir pista local larga en un Deck DJ

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-290-DJ22-FILE-BACKED-DECK`
- **Nombre Canónico:** Cargar y reproducir una pista local en un deck DJ
- **Fase Asociada:** Fase 2
- **Actor Principal:** DJ / Músico
- **Actores Secundarios:** Sistema Operativo, Motor de Audio C11, worker de análisis BPM
- **Estado:** Review

## 1. Descripción Breve y Propósito

Permite cargar una pista local larga en Deck A o B sin mantener simultáneamente el archivo completo y su PCM decodificado en memoria. El motor reproduce desde un ring acotado y el análisis de tempo informa BPM cuando haya evidencia suficiente.

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    DJ((DJ / Músico))
    subgraph Tunner ["Tunner local"]
        Load(["Cargar pista local"])
        Analyze(["Analizar BPM por bloques"])
        Stream(["Decodificar en worker nativo"])
        Deck(["Reproducir, seek y loop"])
    end
    DJ --> Load
    Load --> Analyze
    Load --> Stream
    Stream --> Deck
    Analyze --> Deck
```

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones

1. El usuario seleccionó Deck A o B.
2. El archivo tiene un path local legible y el motor C11 está disponible; en caso contrario se selecciona el fallback de bytes.

### 3.2 Postcondiciones

1. El deck reproduce o reporta error sin bloquear UI.
2. La memoria de reproducción no depende de la duración del archivo.
3. BPM y waveform se actualizan solo si pertenecen a la generación actual.

## 4. Diagrama de Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor DJ
    participant UI as Loader DJ
    participant VM as Track Loader
    participant Native as Motor C11 / File Stream
    participant Analyzer as Worker BPM
    DJ->>UI: seleccionar archivo para Deck A
    UI->>VM: path, metadata
    VM->>Native: start_file_stream(A, path)
    VM->>Analyzer: analizar(path, generación)
    Native->>Native: decoder por bloques -> ring SPSC
    Analyzer->>Analyzer: RMS / onset / autocorrelación incremental
    Analyzer-->>VM: BPM o desconocido
    VM-->>UI: metadata y resultado vigente
    DJ->>UI: seek / loop / stop
    UI->>Native: control del stream A
```

## 5. Flujo Principal

1. El DJ elige un archivo local y un deck.
2. La presentación pasa el path sin materializar el archivo a bytes.
3. El motor inicia el productor nativo del deck.
4. El worker BPM decodifica bloques y actualiza acumuladores de memoria acotada.
5. UI conserva título/duración y presenta BPM al completar una estimación confiable.
6. El DJ usa play, seek, loop o stop sobre el deck activo.

## 6. Flujos Alternativos y Excepciones

- **Sin path local:** conservar carga por bytes para web/asset/contenido embebido.
- **Archivo inválido o borrado:** detener o silenciar el deck y reportar el error.
- **Cancelación/reemplazo rápido:** invalidar generación y descartar callbacks de trabajo anterior.
- **Silencio o duración insuficiente:** no publicar BPM detectado.
- **Deck opuesto activo:** operar solo el stream destino y preservar el otro deck.

## 7. Criterios de Calidad

- Callback de audio sin I/O, asignaciones, locks ni espera.
- Análisis con memoria (O(ell_{max})) independiente del tamaño del archivo.
- Resultado incremental dentro de 1 BPM de la referencia en corpus determinista.
- Seek/loop/stop y reemplazo de pista deterministas para ambos decks.
