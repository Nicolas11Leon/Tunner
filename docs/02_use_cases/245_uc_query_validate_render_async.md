# Use Case 245: Consulta, Validación Musical y Render Asíncrono con Resource Link (SYN-01)

## Metadatos del Documento
- **ID del Documento:** `UC-245-QUERY-VALIDATE-RENDER-ASYNC`
- **Título Oficial:** Consulta, Validación Musical y Render Asíncrono con Resource Link
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 6 / Audit 2 (Story #365)
- **Autor Principal:** AI Assistant / Tunner Core Engineering

---

## 1. Resumen Ejecutivo
Este caso de uso formaliza las capacidades avanzadas de Model Context Protocol (MCP) introducidas en la historia **A2-US-6.7 (#365)**:
1. **`tunner_score_query`**: Consulta paginada de partituras activas con formatos `json_compact`, `abc` y `roman_analysis`.
2. **`tunner_score_validate`**: Validación exhaustiva en 4 pilares: `meter` (duración vs compás), `ranges` (tesitura A0-C8), `voice_leading` (quintas/octavas paralelas), y `spelling` (ortografía tonal vs armadura).
3. **`tunner_render`**: Renderizado asíncrono con selección de instrumentos General MIDI (GM) por parte y retorno estructurado de `resource_link` con su respectivo `mimeType` (`audio/wav`, `audio/midi`, `application/pdf`, etc.).
4. Inclusión de estas herramientas en el perfil `--toolset=composition`.

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Client["LLM / MCP Client"] -->|tunner_score_query| Query["Consulta Paginada (json_compact, abc, roman_analysis)"]
    Client -->|tunner_score_validate| Validate["Validación de 4 Pilares (Meter, Ranges, Voice Leading, Spelling)"]
    Client -->|tunner_render| Render["Render Asíncrono con GM Instruments y Resource Links"]
    
    Query --> ActiveScore["Active ScoreSession"]
    Validate --> ActiveScore
    Render --> ActiveScore
    Render --> WorkspaceFiles["Workspace Sandboxed Files (WAV/MIDI/PDF/MusicXML/ABC)"]
```

---

## 3. Diagrama de Secuencia y Flujo (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    participant Client as LLM Client
    participant Dispatcher as McpDispatcher
    participant Module as NotationEditorMcpModule
    participant Facade as TunnerHeadlessFacade
    participant Exporters as Exporters / Renderers

    Client->>Dispatcher: tools/call (tunner_score_query / validate / render)
    Dispatcher->>Module: invoke tool handler
    Module->>Facade: access activeScore / ScoreSession
    Facade-->>Module: HierarchicalScore entity
    Module->>Exporters: execute query slice, validation checks, or async render
    Exporters-->>Module: analysis, validation report, or generated binary files
    Module-->>Dispatcher: McpToolResult with structuredContent & resource_link
    Dispatcher-->>Client: JSON-RPC response with resource links & MIME types
```

---

## 4. Precondiciones, Flujo Principal y Excepciones

### Precondiciones
- El servidor MCP headless está inicializado (`initialize` y `notifications/initialized` completados).
- Existe una partitura activa en la sesión (`tunner://score/active`).

### Flujo Principal
1. El cliente invoca `tunner_score_query`, `tunner_score_validate` o `tunner_render`.
2. El sistema procesa la solicitud respetando la paginación, validaciones estrictas o renderizado asíncrono.
3. Se devuelven los resultados estructurados junto con los enlaces a recursos (`resource_link`) tipados con el `mimeType` correcto.

### Flujos Alternativos y de Error
- **Sin partitura activa:** Retorna un error descriptivo indicando que no hay partitura en sesión.
- **Parámetros inválidos:** El validador de esquemas de entrada rechaza valores fuera de rango o tipos incorrectos con códigos estándar MCP (-32602).
