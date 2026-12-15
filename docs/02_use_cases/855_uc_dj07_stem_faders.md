# UC-855: Ajustar stems del deck
- Actor: DJ
- Estado: Review
- Fase: Fase 1

## Caso de uso
```mermaid
flowchart LR
  D[DJ] --> G((Ajustar ganancia))
  D --> M((Silenciar stem))
```

## Secuencia
```mermaid
sequenceDiagram
  actor D as DJ
  participant V as Mezclador
  participant E as Estado del deck
  D->>V: Mueve fader
  V->>E: Actualiza ganancia del stem
  E-->>V: Estado actualizado
```

## Precondiciones
La consola muestra un deck.

## Flujo principal
1. El DJ selecciona el fader del stem.
2. El sistema actualiza la ganancia del deck y aplica la mezcla.

## Flujos alternativos y de error
Mute conserva la ganancia configurada. Se descartan valores no finitos.

## Postcondiciones
Los demás stems y decks mantienen sus valores.
