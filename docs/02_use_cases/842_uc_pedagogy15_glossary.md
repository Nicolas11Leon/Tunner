# UC-842: Consultar glosario
## Actores
Estudiante.
```mermaid
flowchart LR
 A[Estudiante] --> B((Buscar término))
 A --> C((Escuchar ejemplo))
```
## Secuencia
```mermaid
sequenceDiagram
 actor A as Estudiante
 participant V as Glosario
 participant S as Sintetizador
 A->>V: Buscar término
 V-->>A: Definición y ejemplo
 A->>V: Escuchar
 V->>S: Reproducir notas
```
## Precondiciones y postcondiciones
El estudio está abierto. Al cerrar se cancelan notas pendientes.
## Flujo principal
Abrir el comando, buscar un término y escuchar su ejemplo.
## Alternativas y errores
Una búsqueda vacía muestra todo el catálogo. Sin coincidencias se informa al estudiante.
