# UC-854: Confirmación de nota estable
- Actor: músico
- Estado: Review
- Fase: Fase 1

## Caso de uso
```mermaid
flowchart LR
  M[Músico] --> U((Confirmar nota estable))
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant C as Controlador
  participant D as Detector
  participant V as Afinador
  M->>C: Sostiene una nota
  C->>D: Nota, cents, tiempo
  D-->>C: Estado de estabilidad
  C->>V: Telemetría
  V-->>M: Confirmación tras 600 ms
```

## Precondiciones
Captura activa y frecuencia válida.

## Flujo principal
1. El músico sostiene una nota dentro de ±1 cent.
2. El detector acumula tiempo continuo para esa nota.
3. Después de más de 600 ms se muestra la confirmación.

## Flujos alternativos y de error
Si cambia la nota, se supera la tolerancia o cesa la señal, se elimina la confirmación y se reinicia la medición.

## Postcondiciones
El estado refleja la última observación válida.
