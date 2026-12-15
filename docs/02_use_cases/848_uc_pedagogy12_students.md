# UC-848 — Seleccionar estudiante
## Actores
Docente, estudiante y aplicación.
```mermaid
flowchart LR
 D[Docente] --> S((Seleccionar estudiante))
 D --> C((Crear estudiante))
 S --> H((Consultar progreso))
```
```mermaid
sequenceDiagram
 Docente->>Aplicación: Selecciona estudiante
 Aplicación->>Biblioteca: Guarda progreso activo
 Aplicación->>Biblioteca: Recupera perfil elegido
 Aplicación-->>Docente: Presenta progreso
```
## Precondiciones
Biblioteca local disponible.
## Flujo principal
Crear o seleccionar un perfil, consultar y continuar su práctica.
## Alternativas y errores
Un nombre vacío se rechaza. Un fallo de escritura conserva el perfil activo.
## Postcondiciones
El progreso queda asociado al estudiante elegido.
