# UC-816 — Editar beatgrid
## Actor y objetivo
El DJ corrige la cuadrícula de un deck para alinear los pulsos de una pista.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> Editar([Editar beatgrid])
  Editar --> Tap([Marcar tempo])
  Editar --> Ajustar([Ajustar origen y BPM])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant UI as Editor
  participant VM as ViewModel
  participant D as Deck
  DJ->>UI: Abrir editor
  DJ->>UI: Ajustar o marcar pulsos
  UI->>UI: Validar borrador
  DJ->>UI: Aplicar
  UI->>VM: Guardar cuadrícula
  VM->>D: Actualizar BPM y origen
  D-->>UI: Estado actualizado
```
## Precondiciones
El deck está disponible y dispone de una posición de pista.
## Flujo principal
Abrir el editor, corregir el tempo y el origen, revisar y aplicar.
## Flujos alternativos y errores
Las pulsaciones insuficientes conservan el tempo anterior. Una entrada inválida impide aplicar. Cancelar descarta el borrador.
## Postcondiciones
Solo cambia la cuadrícula del deck seleccionado. La velocidad de reproducción permanece igual.
