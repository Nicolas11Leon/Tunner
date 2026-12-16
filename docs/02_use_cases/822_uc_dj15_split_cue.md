# UC 822: Preescucha Split-Cue

## Actor
DJ

## Casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> A((Seleccionar pistas))
  DJ --> B((Activar Split-Cue))
  DJ --> C((Escuchar master y cue))
```

## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant VM as Consola
  participant E as Motor
  DJ->>VM: Seleccionar cue y activar Split-Cue
  VM->>E: Publicar selección
  E->>E: Mezclar señales antes del fader
  E-->>DJ: Cue L y master R
```

## Precondiciones
Motor nativo y salida estéreo disponibles.

## Flujo principal
Seleccionar pistas, activar la división y escuchar ambas señales.

## Flujos alternativos y errores
Sin pistas seleccionadas, L queda en silencio. Al desactivar la división se recupera el estéreo. Sin motor nativo la función no está disponible.

## Postcondiciones
La captura del master conserva la mezcla original.
