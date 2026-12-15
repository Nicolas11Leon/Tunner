# UC-818 — Consultar fase
## Actor y objetivo
El DJ consulta el desfase para alinear dos pistas.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> C([Consultar fase])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant HUD
  participant D as Dominio
  HUD->>D: Solicitar diferencia de fase
  D-->>HUD: Diferencia o indisponibilidad
  HUD-->>DJ: Mostrar indicador
```
## Precondiciones
El HUD está visible.
## Flujo principal
Con ambos decks reproduciendo, el indicador muestra el desfase firmado.
## Flujos alternativos y errores
Si un deck está detenido o su cuadrícula es inválida, se indica indisponibilidad.
## Postcondiciones
La consulta no modifica el estado de reproducción.
