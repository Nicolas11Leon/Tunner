# UC-274: Registrar timbre multipista sin bloquear UI

## Actor y estado

- **Actor primario:** músico que graba una sesión de práctica.
- **Actores secundarios:** Tuner ViewModel, PracticeRecorderController, `IHeavyComputeRunner`.
- **Precondiciones:** existe una sesión de grabación activa; se reciben muestras de pitch y, opcionalmente, PCM.
- **Postcondiciones:** los puntos de pitch se registran al instante; el timbre de muestras PCM válidas se calcula en background y se agrega con el mismo timestamp, sin cola creciente.

## Diagrama de casos de uso

```mermaid
flowchart LR
    U[Músico] --> R((Grabar toma multipista))
    R --> P[Registrar TimedPitchSample]
    R --> T((Analizar timbre PCM))
    T --> Q[Cola de un activo + un pendiente]
    Q --> W[Isolate mediante IHeavyComputeRunner]
    W --> S[Agregar TimedSpectralSample con timestamp]
    U --> X((Detener grabación))
    X --> F[Drenar último análisis antes de guardar]
```

## Flujo principal

1. El afinador entrega frecuencia, cents, nota y ventana PCM al grabador.
2. El controlador calcula timestamp y agrega el punto de pitch en el hilo actual.
3. Si hay tono audible y PCM, crea `TransferableTypedData` y un job con datos primitivos.
4. Si el worker está libre, agenda el análisis armónico y RMS; si está ocupado, guarda el job como pendiente.
5. Si llega otro PCM mientras hay un pendiente, reemplaza el más antiguo por el reciente.
6. El worker materializa el PCM una vez, calcula timbre y RMS y devuelve resultados numéricos.
7. El controlador valida la generación y añade la muestra espectral con el timestamp de captura.
8. Al detener, espera el activo y el pendiente más reciente, y luego guarda la toma.

## Flujos alternativos y errores

- **A1: no hay PCM:** registra pitch, no inicia análisis ni inventa timbre.
- **A2: cola ocupada:** conserva la muestra de pitch, reemplaza el pendiente espectral previo y cuenta el descarte.
- **A3: clear/reinicio:** aumenta generación; resultados de generaciones anteriores no se aplican.
- **E1: error del worker:** registra advertencia, mantiene el punto de pitch y continúa procesando eventos posteriores.
- **E2: dispose:** borra el pendiente, invalida el activo y libera el controlador sin esperar cómputo externo.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor M as Músico
    participant T as TunerAudioDspController
    participant C as PracticeRecorderController
    participant Q as Cola latest-wins
    participant I as IHeavyComputeRunner
    participant S as MultiTrackSession
    M->>T: Capturar ventana de pitch y PCM
    T->>C: recordSampleForMultiTrack(...)
    C->>S: Añadir TimedPitchSample(timestamp)
    alt PCM válido
        C->>C: Crear TransferableTypedData
        alt Worker libre
            C->>I: Analizar armónicos y RMS
        else Worker ocupado
            C->>Q: Guardar pendiente único
            opt Llega otro PCM antes del drenaje
                Q->>Q: Reemplazar pendiente anterior
            end
        end
        I-->>C: Resultado numérico
        C->>C: Validar generación
        C->>S: Añadir TimedSpectralSample al timestamp de captura
    else PCM ausente
        C-->>S: Mantener solo muestra de pitch
    end
    M->>C: Detener grabación
    C->>I: Esperar activo y último pendiente
    I-->>C: Drenaje completado
    C->>S: Crear y persistir toma
```
