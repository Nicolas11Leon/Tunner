# Caso de Uso (UC-240): Protocolo MCP Actualizado y Ciclo de Vida

- **ID del Caso de Uso:** `UC-240`
- **Título:** Interacción con el Servidor MCP Actualizado con Validación de Esquemas y Ciclo de Vida
- **Fase Asociada:** Fase 2 / Auditoría P6

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Client["Cliente MCP / LLM"] -->|Initialize (v2025-03-26 / v2025-06-18)| Dispatcher["McpDispatcher"]
    Dispatcher -->|Valida Ciclo de Vida| Registry["McpRegistry / Tool Validator"]
    Registry -->|Ejecuta con structuredContent & outputSchema| Tool["McpToolDefinition"]
    Tool -->|Retorna McpToolResult con anotaciones y resource_link| Client
```

---

## 2. Flujo Principal y Alternativo
1. **Flujo Principal:** El cliente envía `initialize` con la versión soportada. El servidor responde con sus capacidades y versión negociada. El cliente envía `notifications/initialized`. Posteriormente invoca herramientas con argumentos validados contra `inputSchema`, recibiendo `structuredContent`, `outputSchema` y anotaciones.
2. **Flujo de Excepción:** Si se invoca una herramienta sin haber completado `initialize` o con argumentos inválidos según el `inputSchema`, el servidor retorna un error JSON-RPC o un resultado de error con `isError: true` de forma controlada sin excepciones no capturadas.
