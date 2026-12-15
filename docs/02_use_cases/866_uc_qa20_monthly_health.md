# UC-866 — Consultar informe de salud técnica

## Actor y objetivo
El mantenedor consulta las métricas de la revisión.

```mermaid
flowchart LR
  M[Mantenedor] --> U((Consultar informe))
  U --> G((Generar informe mensual))
```

```mermaid
sequenceDiagram
  participant A as GitHub Actions
  participant T as Herramienta
  participant G as GitHub API
  A->>T: Generar cobertura
  A->>G: Consultar incidencias abiertas
  G-->>A: Total
  A->>T: Analizar fuentes y LCOV
  T-->>A: Informe Markdown
  A-->>A: Publicar resumen y artefacto
```

Precondiciones: revisión disponible y permisos de lectura de issues.
Postcondiciones: informe asociado a la ejecución.
Flujo principal: ejecutar pruebas, consultar incidencias, calcular métricas y publicar.
Alternativas: el mantenedor inicia el flujo manualmente. Si faltan datos o falla la API, la ejecución falla sin publicar un informe incompleto.
