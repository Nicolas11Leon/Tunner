# Plan de implementación — QA-06 Catálogo técnico MCP

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA-06-2026-01`
- **Título de la Implementación:** Documentar los módulos MCP registrados de Tunner
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no cambia arquitectura ni dependencias
- **Documento Funcional Base:** [Especificación técnica de módulos MCP](../03_technical_specifications/qa06_mcp_module_catalog.md)

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario

Publicar una especificación técnica verificable para los 23 módulos MCP del perfil completo, con responsabilidad, registro de herramientas/recursos/prompts, límites de seguridad, modos de ejecución y referencias al código fuente vigente.

### 1.2 Límites del Alcance

- **Incluido:** documentación de la composición MCP, protocolo, seguridad, perfil `all` y `composition`, inventario runtime de primitivas, criterios de actualización y pruebas de consistencia.
- **Excluido:** modificar handlers, schemas, permisos, catálogo funcional o comportamiento runtime de las herramientas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de SDKs:** No se modifica Dart, Flutter ni dependencia alguna.
- **Riesgo tecnológico:** Solo documentación; sin impacto sobre runtime ni dependencias nativas.
- **Fuente de verdad:** Registro producido por `TunnerMcpBootstrap` y descriptors MCP emitidos por `McpRegistry`.

## 3. Plan Paso a Paso

1. [x] Leer reglas del proyecto y plantillas canónicas.
2. [x] Inspeccionar bootstrap, módulos y primitivas MCP registradas.
3. [x] Documentar responsabilidades por módulo y esquemas MCP publicados.
4. [x] Alinear los comentarios del bootstrap y el test E2E con los 23 módulos reales.
5. [x] Verificar inventario contra el servidor headless y correr validaciones disponibles.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base actual de `qa`.
- **Mitigación Inmediata:** revertir el commit documental; no hay cambios runtime.

## 5. Criterios de Aceptación

- Los 23 módulos del perfil completo están enumerados con responsabilidad y fuente.
- Herramientas, recursos y prompts corresponden al registro real emitido por MCP.
- Se distingue claramente `all` del perfil `composition` y de los diagnósticos del servidor.
- La documentación no atribuye al servidor capacidades que el registro no publica.
