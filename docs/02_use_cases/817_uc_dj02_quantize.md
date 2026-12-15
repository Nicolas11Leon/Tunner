# UC-817 — Cuantizar cues y loops
## Actor y objetivo
El DJ activa Quantize para ajustar posiciones al beatgrid.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> Q([Activar Quantize])
  DJ --> C([Disparar cue])
  DJ --> L([Iniciar loop])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant UI
  participant D as Dominio
  participant P as Reproductor
  DJ->>UI: Activar y disparar
  UI->>D: Solicitar posición
  D->>D: Calcular pulso cercano
  D-->>UI: Posición ajustada
  UI->>P: Seek cuando corresponde
```
## Precondiciones
El deck dispone de una pista y una cuadrícula válida.
## Flujo principal
Activar Quantize, crear o disparar un cue, o iniciar un loop.
## Flujos alternativos y errores
Con el modo desactivado se conserva el tiempo libre. Sin pulsos válidos se conserva la posición limitada.
## Postcondiciones
El destino seleccionado se encuentra en el pulso válido más cercano cuando la cuantización está disponible.
