# Plan de Implementación: A2-US-6.2 Protocolo MCP actualizado: versión, structuredContent, schemas y ciclo de vida

- **ID del Plan:** `PLAN-FASE2-MCP-2026-062`
- **Título de la Implementación:** Protocolo MCP Actualizado: Versión (`2025-03-26` / `2025-06-18`), `structuredContent`, `outputSchema`, `annotations`, Validador de `inputSchema`, `resource_link` con `mimeType`, ciclo de vida estricto y lotes JSON-RPC.
- **Fase del Proyecto:** Fase 2 / Auditoría P6
- **Estado:** `Aprobado` y `En Progreso`
- **ADR Relacionado:** `docs/04_adrs/0255_mcp_protocol_v2_spec.md`
- **Documento Funcional Base:** `docs/02_use_cases/240_uc_mcp_protocol_v2.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Actualizar la suite de transporte, despacho, registro y tipos de datos del servidor MCP integrado en `tunner_mcp` para cumplir con los estándares modernos del Model Context Protocol (MCP), incorporando:
1. **Negociación de Versión del Protocolo:** Soporte para versiones estables vigentes (`2025-03-26`, `2025-06-18`) con fallback al máximo común denominador y rechazo de notificaciones/peticiones previas a `initialize` conforme al ciclo de vida.
2. **Estructuras Avanzadas de Herramientas y Resultados:** `structuredContent`, `outputSchema` y anotaciones (`readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`) en `McpToolDefinition` y `McpToolResult`.
3. **Validador Robusto de `inputSchema`:** Validación en `McpRegistry` / `McpDispatcher` de propiedades requeridas (`required`), types (`type`), enumeraciones (`enum`), rangos (`minimum`/`maximum`), devolviendo fallos como `McpToolResult.error(...)` con `isError: true` o error JSON-RPC estándar sin excepciones no controladas.
4. **Recursos Multimedia con MIME Type:** Soporte de `resource_link` con `mimeType` para binarios en `McpContent` / `McpToolResult`.
5. **Robustez JSON-RPC:** Soporte completo de peticiones por lotes (batch) y validación estricta de identificadores (`id`).

---

## 2. Plan Paso a Paso de Ejecución
- [x] Redacción de documentación canónica.
- [ ] Actualización de primitivas y dispatcher MCP.
- [ ] Pruebas unitarias en `test/mcp/a2_us_6_2_mcp_protocol_v2_test.dart`.
