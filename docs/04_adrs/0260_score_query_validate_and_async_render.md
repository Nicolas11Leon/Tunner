# ADR 0260: Score Query, Multi-Pillar Validation, and Asynchronous Rendering with Resource Links

## Metadata
- **ID:** `ADR-0260`
- **Title:** Architecture Decision Record for Score Query, Validation Pillars, and Async Render with Resource Links
- **Status:** Accepted
- **Date:** 2026-12-03
- **Phase:** Phase 6 / Audit 2 (Story #365)

---

## Context
El asistente LLM y los clientes MCP necesitan la capacidad de consultar porciones específicas de partituras (paginación), validar la integridad musical a través de múltiples dimensiones (compás, tesitura A0-C8, conducción de voces, ortografía tonal) y solicitar renderizados asíncronos que expongan archivos multimedia mediante enlaces tipados (`resource_link` con `mimeType`).

## Decision
1. Implementar `tunner_score_query` soportando paginación por compases y múltiples representaciones (`json_compact`, `abc`, `roman_analysis`).
2. Ampliar `tunner_score_validate` para evaluar de forma modular los 4 pilares musicales clave.
3. Proveer `tunner_render` asíncrono que genere archivos en el workspace y retorne `resource_link` con `mimeType`.
4. Incluir todas estas herramientas en `--toolset=composition`.

## Consequences
- **Positive:** El LLM puede inspeccionar y verificar partituras grandes de manera eficiente sin saturar la ventana de contexto, y referenciar archivos multimedia renderizados de forma estándar.
- **Negative:** Ninguna.
