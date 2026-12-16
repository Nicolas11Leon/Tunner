# UC-849 — Finalizar evaluación de práctica
## Actores
Estudiante y evaluador.
```mermaid
flowchart LR
 E[Estudiante] --> F((Finalizar toma))
 F --> C((Calcular informe))
```
```mermaid
sequenceDiagram
 Estudiante->>Aplicación: Finalizar
 Aplicación->>Ejecutor: Instantánea de notas
 Ejecutor-->>Aplicación: Informe
 Aplicación-->>Estudiante: Mostrar resultado
```
## Precondiciones
Existen evaluaciones de notas.
## Flujo principal
Capturar notas, calcular y guardar el informe.
## Alternativas y errores
Una toma vacía no genera informe. Un fallo conserva las notas para reintentar.
## Postcondiciones
El informe se publica una vez completado.
