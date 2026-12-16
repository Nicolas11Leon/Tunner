# UC-209: Consultar la especificación de módulos MCP

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-209-MCP-MODULE-DOCUMENTATION`
- **Nombre Canónico:** Consultar la especificación de módulos MCP
- **Fase Asociada:** Fase 4
- **Actor Principal:** Desarrollador o mantenedor
- **Actores Secundarios:** Servidor MCP headless, documentación técnica
- **Estado:** Review

## 1. Descripción Breve y Propósito

El mantenedor consulta el catálogo técnico para conocer la composición efectiva del servidor MCP, sus primitivas publicadas, seguridad y límites operativos sin inferir capacidades de nombres de módulos.

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    Maintainer((Desarrollador / Mantenedor))
    subgraph TunnerMcp["Tunner MCP"]
        Docs([Consultar catálogo técnico MCP])
        Bootstrap([Inspeccionar composición del bootstrap])
        Registry([Leer inventario registrado])
        Security([Revisar límites y transporte])
    end
    Maintainer --> Docs
    Docs --> Bootstrap
    Docs --> Registry
    Docs --> Security
```

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones

1. El mantenedor tiene acceso al repositorio y a `docs/03_technical_specifications/`.
2. El código MCP de referencia corresponde al commit documentado.

### 3.2 Postcondiciones

1. El mantenedor encuentra responsabilidades, primitivas MCP y límites por módulo.
2. La documentación señala la fuente y fecha de extracción del inventario.
3. No cambia el comportamiento del servidor ni el workspace del usuario.

## 4. Diagrama de Flujo y Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor M as Mantenedor
    participant D as Documentación MCP
    participant B as TunnerMcpBootstrap
    participant R as McpRegistry
    M->>D: Abre la especificación
    D-->>M: Presenta arquitectura, módulos y primitivas
    M->>B: Contrasta perfil y orden de composición
    B->>R: Registra módulos y descriptores
    R-->>M: tools/list, resources/list y prompts/list
    D-->>M: Explica permisos, errores y modos headless
```

## 5. Flujo Principal

1. El mantenedor abre la especificación de módulos MCP.
2. Identifica el módulo o perfil que necesita.
3. Consulta las herramientas, recursos, prompts, schemas y archivos que implementan el módulo.
4. Contrasta los datos con el registro emitido por el servidor para el commit actual.

## 6. Flujos Alternativos y Excepciones

- **A1: nueva primitiva posterior al snapshot.** El documento identifica la fecha/hash del inventario y dirige a `tools/list`, `resources/list` y `prompts/list` como fuente viva.
- **E1: módulo no registrado en el perfil seleccionado.** Se explica si queda fuera de `all` o del perfil enfocado `composition`.
- **E2: diferencia documental/runtime.** El lector informa el desajuste y actualiza el catálogo a partir del registro, no del nombre esperado.

## 7. Criterios de Calidad

- Inventario coherente con el registro MCP del perfil documentado.
- No expone archivos arbitrarios ni promete acceso de red.
- Mantiene separadas las descripciones humanas, schemas ejecutables y resultados de handlers.
