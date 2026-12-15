# UC 835: guardar y cargar un patch

## Actor y objetivo
El músico recupera la configuración del rack.

```mermaid
flowchart LR
  M[Músico] --> G((Guardar patch))
  M --> C((Cargar patch))
```

## Precondiciones
Existe un rack o un proyecto legible.

## Flujo principal
Se serializan módulos, parámetros y rutas. Al cargar se reconstruyen los puertos y se conectan.

```mermaid
sequenceDiagram
  actor M as Músico
  participant R as Rack
  participant P as Proyecto
  M->>R: Guardar
  R->>P: Serializar estado
  M->>R: Cargar
  R->>P: Leer estado
  R->>R: Restaurar módulos y rutas
```

## Alternativas y errores
Un archivo inválido informa el error. Los campos antiguos ausentes usan valores predeterminados.

## Postcondiciones
La topología y sus parámetros recuperan sus valores guardados.
