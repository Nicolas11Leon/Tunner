# UC-271: Lectura escrita y de concierto en el afinador (TUNER-11)

- **ID:** `UC-271`
- **Actor primario:** Músico que afina un instrumento transpositor
- **Objetivo:** Comparar la nota de partitura con el sonido de concierto captado.
- **Precondiciones:** Afinador abierto, perfil activo y telemetría acústica disponible.
- **Postcondiciones:** Se muestran ambas notas en la barra persistente; frecuencia y cents describen el sonido captado.

## Diagrama de Casos de Uso
```mermaid
flowchart LR
  musician[Músico] --> usecase((Consultar nota escrita y nota de concierto))
  usecase --> tuner[Afinador Tunner]
  tuner --> transposition[InstrumentTranspositionService]
  tuner --> telemetry[Telemetría acústica]
```

## Flujo Principal / Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant UI as Afinador
  participant T as Telemetría acústica
  participant X as InstrumentTranspositionService
  M->>UI: Selecciona perfil transpositor y activa micrófono
  T-->>UI: Nota de concierto, frecuencia y cents
  UI->>X: getWrittenNote(nota de concierto, perfil)
  X-->>UI: Nota escrita según semitonos del perfil
  UI-->>M: Muestra nota escrita y Real con nota de concierto
```

## Flujo principal
1. El músico selecciona un instrumento en Bb, Eb, F o G.
2. El afinador recibe una nota detectada; frecuencia y cents siguen en tono de concierto.
3. El afinador consulta el servicio canónico para derivar la nota escrita.
4. La barra profesional muestra ambas notas rotuladas.

## Flujos alternativos / error
- **A1 — Perfil en Do:** presenta solo la nota detectada, sin conversión.
- **A2 — Sin señal:** presenta `--` para ambas lecturas.
- **A3 — Nombre no analizable:** conserva el comportamiento seguro del servicio; no se aplica conversión propia en UI.

| Tono | Escrito a concierto | Do4 escrito suena |
|---|---:|---|
| Bb | -2 semitonos | Sib3 |
| Eb | -9 semitonos | Mib3 |
| F | -7 semitonos | Fa3 |
| G | -5 semitonos | Sol3 |
