# UC-221: renderizar una partitura offline con renderer modular

## Metadatos

- **ID:** UC-221
- **Clasificación:** Audio / QA-23
- **Estado:** Draft
- **Actor primario:** consumidor de dominio de audio
- **Stakeholders:** músico, mantenedor de audio, QA

## Objetivo

Convertir eventos de partitura en PCM y WAV sin cambiar la salida al separar las responsabilidades internas del renderer.

## Diagrama de casos de uso

```mermaid
flowchart LR
  Consumer[Consumidor de dominio] --> Render((Renderizar partitura offline))
  Render --> Events[Extraer eventos musicales]
  Render --> Engine[Renderizar con SF2, pool o fallback]
  Render --> Codec[Codificar WAV canónico]
  QA[Pruebas de regresión] --> Compare((Comparar PCM y WAV))
```

## Precondiciones

- El score/event list y sample rate cumplen los contratos de dominio.
- Si se entrega un motor, su sesión dedicada puede crearse o se conserva la ruta de fallback previa.

## Flujo principal

1. El consumidor solicita muestras o WAV desde la API pública existente.
2. La fachada determina duración y extrae eventos usando el tempo efectivo.
3. El motor disponible renderiza eventos mediante su ruta previa.
4. La salida se mezcla en PCM y, si se pidió WAV, se delega al codec canónico.
5. QA compara longitud, muestras y bytes representativos con la referencia.

## Diagrama de secuencia

```mermaid
sequenceDiagram
  actor Consumer as Consumidor
  participant Facade as OfflineScoreWavRenderer
  participant Timing as Operaciones temporales
  participant Engine as Motor offline
  participant Codec as CanonicalWavCodec
  Consumer->>Facade: renderScoreToWav(score, bpm)
  Facade->>Timing: duración y eventos
  Timing-->>Facade: eventos y duración
  Facade->>Engine: renderEventsSamples
  Engine-->>Facade: PCM
  Facade->>Codec: encodeMono(PCM, formato)
  Codec-->>Facade: WAV
  Facade-->>Consumer: bytes WAV
```

## Postcondiciones

- La sesión creada se libera siempre.
- Se conserva sample rate, número de frames y contenido de audio del comportamiento previo.
- El codec mantiene header, escala y cuantización como autoridad del formato.

## Flujos alternativos y error

- Score vacío: se conserva la duración/buffer mínimo definido por el renderer.
- Motor no disponible: se usa la misma precedencia de fallback ya existente.
- Error de render: se libera la sesión en `finally` y el error se propaga.
- Evento nulo, negativo o fuera del rango: se conserva el clamp/skip definido por el motor.
