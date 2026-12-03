# Plan de Implementación: Prompts MCP de Flujo Compositivo (A2-US-6.9)

- **ID del Plan:** `PLAN-FASE2-MCP-2026-69`
- **Título de la Implementación:** Prompts MCP de Flujo Compositivo (`tunner_compose_song`, `tunner_harmonize_melody`, `tunner_hum_to_arrangement`)
- **Fase del Proyecto:** Fase 2 / Fase 6
- **Estado:** Completado
- **ADR Relacionado:** `docs/04_adrs/0261_composition_workflow_mcp_prompts.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_6_9_composition_prompts.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Implementar tres prompts MCP de flujo compositivo en `NotationEditorMcpModule`, asegurando su registro tanto en el perfil completo como en `--toolset=composition`, actualizando los contadores de tests y escribiendo pruebas unitarias E2E específicas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:**
  - Definición de `tunner_compose_song`, `tunner_harmonize_melody`, y `tunner_hum_to_arrangement` en `NotationEditorMcpModule`.
  - Actualización de contadores de prompts en `test/mcp/modules/mcp_notation_modules_test.dart` y `test/mcp/e2e/tunner_mcp_server_e2e_test.dart`.
  - Creación del test dedicado `test/mcp/a2_us_6_9_composition_prompts_test.dart`.
  - Documentación canónica en `docs/`.
- **Excluido:**
  - Modificaciones en motores de audio DSP subyacentes.

---

## 2. Plan Paso a Paso de Ejecución

- [x] **Paso 1:** Redactar documentación y ADR.
- [x] **Paso 2:** Escribir el test preventivo `test/mcp/a2_us_6_9_composition_prompts_test.dart`.
- [x] **Paso 3:** Implementar los 3 prompts en `NotationEditorMcpModule` y actualizar el registro de toolset de composición.
- [x] **Paso 4:** Actualizar los contadores en los tests existentes (`mcp_notation_modules_test.dart` y `tunner_mcp_server_e2e_test.dart`).
- [x] **Paso 5:** Ejecutar análisis estático y pruebas unitarias.
