# UC-846 — Consultar afinaciones de cuerdas

## Actor
Músico.

## Diagrama de casos de uso
```mermaid
flowchart LR
  M[Músico] --> C((Consultar afinaciones))
  M --> R((Escuchar cuerda))
  R --> C
```

## Precondiciones
Afinador abierto y perfil de instrumento seleccionado.

## Flujo principal
1. Abrir referencias del instrumento.
2. Elegir una afinación.
3. Escuchar una cuerda y cerrar el selector.

## Flujos alternativos y errores
Sin catálogo para el perfil, informar que no hay referencias. Al cerrar se detiene el tono.

## Postcondiciones
El afinador conserva su configuración y no queda un tono reproduciéndose.

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant U as Selector
  participant C as Catálogo
  participant S as Sintetizador
  M->>U: Abrir referencias
  U->>C: Consultar perfil
  C-->>U: Afinaciones y cuerdas
  M->>U: Elegir cuerda
  U->>S: Reproducir altura
  M->>U: Cerrar
  U->>S: Detener tono
```
