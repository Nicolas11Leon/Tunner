# ADR-0323: Contratos de protocolo basados en el registro MCP completo

- **Estado:** Aceptado
- **Fecha:** 2026-12-14

## Contexto

Las pruebas MCP existentes cubren protocolo común y herramientas representativas, pero no atan su cobertura al catálogo completo registrado. Ejecutar cada handler válido en una prueba común es inseguro: algunas herramientas escriben archivos, alteran proyectos o activan audio.

## Decisión

Usar el bootstrap de producción para enumerar cada herramienta y validar metadatos/schema y solicitudes inválidas antes del handler. Cada campo requerido se prueba por omisión; cada nombre se prueba con un envelope `arguments` no objeto; cada propiedad primitiva admitida recibe un valor del tipo opuesto. Los casos verifican id y formato de error JSON-RPC/MCP.

## Consecuencias

- Las adiciones o eliminaciones de herramientas actualizan automáticamente la cobertura data-driven.
- Las pruebas no producen efectos externos ni dependen de argumentos de negocio específicos.
- La suite valida la frontera de protocolo y los schemas publicados; la semántica de cada handler continúa cubierta por las pruebas funcionales de su módulo.
- Se reutilizan dependencias y el dispatcher existentes; no se añaden librerías.
