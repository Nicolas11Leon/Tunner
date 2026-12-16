# UC-872 — Saltar pulsos en un deck

## Actor y objetivo
El DJ navega una pista por distancias musicales.

```mermaid
flowchart LR
  DJ[DJ] --> J((Saltar pulsos))
  J --> S((Elegir distancia))
  J --> R((Mover reproductor))
```

## Precondiciones
Un deck dispone de una pista y un tempo válido.

## Flujo principal
El DJ elige distancia y sentido. El sistema calcula el destino, aplica la rejilla si corresponde y mueve el reproductor.

```mermaid
sequenceDiagram
  actor DJ
  participant UI as Controles
  participant D as Dominio
  participant P as Reproductor
  DJ->>UI: Elegir distancia y sentido
  UI->>D: Solicitar salto
  D->>D: Calcular y limitar destino
  D-->>UI: Posición
  UI->>P: Buscar posición
```

## Postcondiciones
El cabezal del deck seleccionado queda en el destino válido. Slip conserva su reloj independiente.

## Alternativas y errores
En los extremos se limita el destino. Un tempo inválido impide el salto.
