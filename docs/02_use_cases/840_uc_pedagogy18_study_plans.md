# UC-840: Compartir planes de estudio

## Actores
Profesor y alumno.

```mermaid
flowchart LR
 P[Profesor] --> E((Exportar plan))
 A[Alumno] --> I((Importar plan))
 A --> L((Abrir lección))
```

## Secuencia
```mermaid
sequenceDiagram
 actor A as Alumno
 participant UI as Catálogo
 participant C as Códec
 participant F as Archivos
 A->>UI: Seleccionar JSON
 UI->>F: Leer archivo
 UI->>C: Validar plan
 C-->>UI: Plan válido
 UI->>F: Guardar biblioteca
 UI-->>A: Mostrar lecciones
```

## Precondiciones y postcondiciones
Existe un catálogo de lecciones. Tras importar, el plan válido queda disponible localmente.

## Flujo principal
El profesor exporta el catálogo. El alumno selecciona el archivo, valida el contenido y abre una lección.

## Alternativas y errores
Cancelar no modifica datos. Un esquema inválido, desconocido o demasiado grande se rechaza.
