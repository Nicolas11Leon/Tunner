# Caso de uso 859: Leer controles del estudio

```mermaid
flowchart LR
  U([Músico]) --> S[Leer partitura o consola]
  S --> A[Ejecutar acción accesible]
```

```mermaid
sequenceDiagram
  actor U as Músico
  participant R as Lector
  participant C as Control
  U->>R: Explorar control
  R->>C: Consultar etiqueta y valor
  U->>R: Activar acción
  R->>C: Seleccionar o ajustar
  C-->>R: Actualizar valor
```

## Precondiciones
Lector de pantalla activo y espacio visible.

## Postcondiciones
El usuario conoce el control y su estado.

## Flujo principal
Explorar el control, leer su valor y ejecutar una acción.

## Flujos alternativos y de error
Sin notas o sin punto asignado se anuncia el estado vacío. Los extremos impiden avanzar fuera del compás.
