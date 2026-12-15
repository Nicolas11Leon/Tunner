# UC-856: Validar el detector con grabaciones

- Actor: mantenedor
- Estado: Review
- Fase: Fase 1

## Caso de uso
```mermaid
flowchart LR
  M[Mantenedor] --> V((Validar tono))
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Mantenedor
  participant C as Corpus
  participant D as Detector
  M->>C: Ejecuta pruebas
  C->>D: Envía grabación
  D-->>C: Estimación
  C-->>M: Compara con referencia
```

## Precondiciones
Las muestras y referencias están disponibles localmente.

## Flujo principal
1. La prueba decodifica cada muestra.
2. Compara el tono estimado con la referencia espectral.

## Flujos alternativos y de error
Una muestra ausente o inválida y una desviación fuera de tolerancia hacen fallar la prueba.

## Postcondiciones
El resultado identifica cada instrumento y nota.
