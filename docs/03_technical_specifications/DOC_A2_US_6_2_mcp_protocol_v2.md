# Documento Técnico: Actualización del Protocolo MCP v2 (Historia #360)

- **ID del Documento:** `DOC-MCP-2026-062`
- **Título Oficial:** Especificación Técnica del Protocolo MCP Actualizado en Tunner
- **Estado:** `Approved`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría P6

---

## 1. Resumen Ejecutivo
Este documento describe la especificación técnica de la actualización del servidor MCP en Tunner para soportar los estándares más recientes de Model Context Protocol, abarcando versionado estricto, esquemas de entrada y salida, contenido estructurado, anotaciones y control de ciclo de vida.

---

## 2. Especificación Funcional

- **REQ-MCP-01:** Negociación de versión de protocolo (`2025-03-26`, `2025-06-18`).
- **REQ-MCP-02:** Ciclo de vida estricto (bloqueo de peticiones y notificaciones ordinarias previas a `initialize`).
- **REQ-MCP-03:** Soporte de `structuredContent`, `outputSchema` y anotaciones (`readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint`).
- **REQ-MCP-04:** Validador de `inputSchema` (`required`, `type`, `enum`, `minimum`, `maximum`).
- **REQ-MCP-05:** Enlaces a recursos (`resource_link`) con `mimeType`.
- **REQ-MCP-06:** Soporte de peticiones batch JSON-RPC.
