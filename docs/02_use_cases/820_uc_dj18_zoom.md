# UC-820 — Ampliar formas de onda
## Actor y objetivo
El DJ inspecciona la alineación temporal de dos pistas.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> Z([Ajustar zoom])
  Z --> V([Consultar formas de onda])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant V as Vista
  participant C as Caché visual
  DJ->>V: Ajustar zoom
  V->>C: Seleccionar nivel visible
  C-->>V: Bins agregados
  V-->>DJ: Dibujar ventana
```
## Precondiciones
La consola está visible.
## Flujo principal
El DJ ajusta el zoom y la vista sigue los cabezales.
## Flujos alternativos y errores
Sin duración válida se muestra la ventana completa. Sin bins se mantienen los indicadores disponibles.
## Postcondiciones
El zoom se conserva mientras la vista permanezca abierta.
