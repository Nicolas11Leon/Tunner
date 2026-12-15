# UC-847 — Reconocer acordes y progresiones
## Actores
Estudiante y entrenador local.

```mermaid
flowchart LR
  E[Estudiante] --> U((Reconocer estímulo))
  U --> P((Reproducir estímulo))
  U --> R((Evaluar respuesta))
```

## Secuencia
```mermaid
sequenceDiagram
  Estudiante->>Entrenador: Selecciona categoría
  Entrenador->>Audio: Reproduce notas
  Estudiante->>Entrenador: Selecciona respuesta
  Entrenador-->>Estudiante: Resultado y solución
```

## Precondiciones
Entrenador abierto y salida de audio disponible.
## Flujo principal
Seleccionar categoría, escuchar, elegir opción y consultar el resultado.
## Alternativas y errores
Se puede repetir el estímulo. Si falla el audio se permite reintentar.
## Postcondiciones
La respuesta queda evaluada y se puede generar otra pregunta.
