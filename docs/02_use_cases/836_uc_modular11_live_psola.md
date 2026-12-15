# UC 836: procesar voz en el rack

## Actor y objetivo
El músico escucha la corrección vocal mientras opera el rack.

```mermaid
flowchart LR
  M[Músico] --> A((Activar autotune))
  M --> C((Ajustar escala))
  A --> P((Procesar bloques))
```

## Precondiciones
El módulo vocal está encendido y recibe PCM y frecuencia válida.

## Flujo principal
El rack envía el bloque al worker y recibe el resultado.

```mermaid
sequenceDiagram
  actor M as Músico
  participant R as Rack
  participant W as Worker
  M->>R: Activar autotune
  R->>W: Bloque y configuración
  W-->>R: Bloque procesado
```

## Alternativas y errores
Los bloques pendientes obsoletos se descartan. Al apagar el módulo se libera el worker.

## Postcondiciones
El rack conserva el resultado vigente y no quedan workers activos al cerrar.
