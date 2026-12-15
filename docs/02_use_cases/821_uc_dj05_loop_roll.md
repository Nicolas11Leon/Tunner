# UC-821 — Ejecutar Loop Roll
## Actor
DJ en la consola.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> L([Activar Auto-Loop])
  DJ --> R([Mantener Loop Roll])
  R --> V([Restaurar posición])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant V as Consola
  participant E as Motor
  DJ->>V: Pulsar roll
  V->>E: Repetir región
  DJ->>V: Liberar
  V->>E: Restaurar posición y región previa
```
## Precondiciones
Pista cargada con BPM válido.
## Flujo principal
Seleccionar longitud, mantener el roll y liberar para recuperar la posición.
## Flujos alternativos
Si no hay espacio suficiente, limitar la región a la pista. Si se cancela la pulsación, restaurar el estado.
## Postcondiciones
El deck recupera su estado de bucle anterior.
