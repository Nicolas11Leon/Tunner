# UC-246: Prompts MCP de Flujo Compositivo

- **ID del Caso de Uso:** `UC-246-COMPOSITION-WORKFLOW-PROMPTS`
- **Nombre Canónico:** `Orquestar flujos compositivos mediante prompts MCP`
- **Fase Asociada:** Fase 2 / Fase 6
- **Actor Principal:** Agente LLM / Asistente AI
- **Actores Secundarios:** Servidor MCP Tunner (`NotationEditorMcpModule`)
- **Estado:** Approved

---

## 1. Descripción Breve y Propósito
Permite al agente consultar mediante `prompts/list` y resolver mediante `prompts/get` flujos musicales guiados paso a paso para componer canciones, armonizar melodías o transformar tarareos en arreglos instrumentales completos.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Agent((Agente LLM))
    subgraph TunnerMCP ["Servidor MCP Tunner"]
        PList(["prompts/list"])
        PGet(["prompts/get"])
        NotationModule["NotationEditorMcpModule"]
    end
    Agent --> PList
    Agent --> PGet
    PList --> NotationModule
    PGet --> NotationModule
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El servidor MCP está inicializado (`initialize`).
2. El módulo `notation_editor` está registrado.

### 3.2 Postcondiciones
1. El agente recibe las instrucciones paso a paso detallando qué herramientas invocar y con qué parámetros.

---

## 4. Flujo Principal

1. El agente invoca `prompts/list`.
2. El servidor retorna la lista completa de prompts incluyendo `tunner_compose_song`, `tunner_harmonize_melody`, y `tunner_hum_to_arrangement`.
3. El agente invoca `prompts/get` pasando el nombre del prompt y los argumentos opcionales (ej. `title`, `key`, `style`, `bpm`).
4. El servidor procesa el builder y retorna el mensaje estructurado con la guía de herramientas.
