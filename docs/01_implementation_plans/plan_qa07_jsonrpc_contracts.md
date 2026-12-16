# PLAN-QA-MCP-2026-07

## Metadatos del Plan

- **Título de la Implementación:** Contratos JSON-RPC para el catálogo MCP completo
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0323](../04_adrs/0323_qa07_mcp_jsonrpc_contracts.md)
- **Documento Funcional Base:** [Especificación QA-07](../03_technical_specifications/qa07_all_mcp_jsonrpc_contracts.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Comprobar por contratos JSON-RPC que el bootstrap publica todas las herramientas del registro, que cada descriptor expone un `inputSchema` estructuralmente válido y que las solicitudes inválidas para cada nombre producen errores MCP con el id correlacionado y sin invocar handlers.

### 1.2 Límites del Alcance

- **Incluido:** pruebas basadas en el registro completo; validación de metadatos, campos requeridos y rechazo de argumentos de tipo incorrecto; verificar serialización y códigos/cuerpos de error.
- **Excluido:** invocar todos los handlers con argumentos válidos, pruebas de lógica específica de cada herramienta, nuevos validadores de JSON Schema y cambios de protocolo de producción.

## 2. Análisis de Dependencias y Tecnologías

- Se reutilizan `TunnerMcpBootstrap`, `McpRegistry` y `McpDispatcher` existentes.
- No se agregan dependencias ni cambia el runtime de producción.
- La fixture crea un workspace temporal y registra el perfil completo en modo headless; los casos negativos se rechazan antes de llegar a handlers.

## 3. Plan Paso a Paso de Ejecución

1. Enumerar el catálogo completo y verificar nombres únicos, schemas objeto y consistencia de `required`/`properties`.
2. Para cada herramienta, comprobar el rechazo JSON-RPC de `arguments` no objeto; omitir cada campo requerido y probar el tipo contrario para cada propiedad primitiva admitida.
3. Verificar ids, códigos y forma serializable para errores de protocolo y de herramienta.
4. Ejecutar pruebas MCP, analyzer, contratos de arquitectura y CI.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` antes de este cambio.
- **Mitigación Inmediata:** revertir el commit de pruebas y documentación; no hay cambios de producción.

## 5. Criterios de Aceptación

- [ ] Todas las herramientas del perfil predeterminado aparecen una vez en `tools/list`.
- [ ] Todos los `inputSchema` tienen forma objeto y campos requeridos declarados.
- [ ] Cada nombre se cubre con un caso de envelope inválido y cada campo requerido con omisión controlada.
- [ ] Las respuestas preservan el id, usan el código JSON-RPC esperado y se serializan como JSON válido.
- [ ] `flutter analyze`, las pruebas dirigidas, las pruebas MCP y CI pasan.
