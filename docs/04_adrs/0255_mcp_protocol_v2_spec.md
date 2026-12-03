# Architecture Decision Record (ADR-0255): Actualización del Protocolo MCP a Versiones 2025 y Capacidades Avanzadas

- **ID del ADR:** `ADR-0255`
- **Título Oficial:** Actualización del Protocolo MCP (`2025-03-26` / `2025-06-18`), `structuredContent`, `outputSchema`, `annotations` y Validación Estricta de Ciclo de Vida y Esquemas.
- **Estado:** `Aprobado`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría P6
- **Autor / Revisor Principal:** Equipo de Arquitectura Tunner / Lead DSP & MCP Architect

---

## 1. Contexto y Declaración del Problema

El ecosistema Model Context Protocol (MCP) ha evolucionado para estandarizar versiones robustas (`2025-03-26` y `2025-06-18`), así como esquemas de salida tipados (`outputSchema`), contenido estructurado (`structuredContent`), anotaciones de comportamiento en herramientas (`readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`), enlaces a recursos multimedia con tipo MIME (`resource_link`), y una gestión estricta del ciclo de vida de conexión (rechazo de peticiones previas a `initialize`, soporte de peticiones en lote JSON-RPC y validación de tipos e invariantes en esquemas de entrada).

---

## 2. Decisión Arquitectónica

Se aprueba y ejecuta la actualización completa de `tunner_mcp` para:
1. Soportar negociación de versiones de protocolo MCP (`2025-03-26`, `2025-06-18`) con fallback y rechazo ante llamadas fuera de secuencia de ciclo de vida.
2. Incorporar `structuredContent`, `outputSchema` y anotaciones avanzadas en herramientas y resultados.
3. Proveer validación automática e infalible de `inputSchema` (`required`, `type`, `enum`, `minimum`, `maximum`) a nivel de `McpRegistry` / `McpDispatcher`, retornando errores estructurados `McpToolResult.error` (`isError: true`) o fallos JSON-RPC limpios.
4. Soportar `resource_link` con `mimeType` para recursos binarios y de texto.
5. Soportar peticiones por lotes (batch JSON-RPC) de manera thread/event-loop segura.

---

## 3. Consecuencias

### Positivas
- Interoperabilidad total con clientes MCP de última generación.
- Garantía de robustez ante entradas malformadas o llamadas prematuras.
- Cero impacto en el bucle principal de audio gracias al diseño asíncrono no bloqueante en Dart puro.
