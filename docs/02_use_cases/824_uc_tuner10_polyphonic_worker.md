# UC 824: Reconocer acordes en el worker

## Actor
Músico

## Casos de uso
```mermaid
flowchart LR
  U((Músico)) --> A((Activar análisis))
  U --> B((Consultar acorde))
```

## Secuencia
```mermaid
sequenceDiagram
  actor U as Músico
  participant UI
  participant W as Worker DSP
  U->>UI: Activar análisis
  UI->>W: PCM y configuración
  W->>W: FFT, croma y tamiz
  W-->>UI: Acorde y voces
  UI-->>U: Mostrar resultado
```

## Precondiciones
Captura activa y reconocimiento habilitado.

## Flujo principal
El worker procesa las muestras y publica las voces y el acorde.

## Flujos alternativos y de error
El silencio produce un resultado vacío. Al cambiar referencia o frecuencia se reconstruyen las tablas.

## Postcondiciones
La interfaz dispone del último resultado calculado.
