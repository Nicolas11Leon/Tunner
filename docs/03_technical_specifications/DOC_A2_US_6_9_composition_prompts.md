# Documentación Técnica: Prompts MCP de Flujo Compositivo (A2-US-6.9)

- **ID del Documento:** `DOC-MCP-2026-69`
- **Título Oficial:** Prompts MCP de Flujo Compositivo y Orquestación de Herramientas
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Última Modificación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Fase 6
- **Autor / Revisor Principal:** Tunner Engineering & Architecture

---

## 1. Resumen Ejecutivo

La historia `A2-US-6.9 (#367)` introduce tres prompts especializados en el módulo MCP de notación (`NotationEditorMcpModule`) para guiar a los agentes LLM a través de flujos compositivos completos sin ambigüedades. Estos prompts cubren la creación de canciones desde cero (`tunner_compose_song`), la armonización de melodías existentes (`tunner_harmonize_melody`), y la conversión de tarareos en arreglos instrumentales polifónicos (`tunner_hum_to_arrangement`). Asimismo, se registran tanto en el perfil completo como en el perfil `--toolset=composition`, y se actualizan los contadores en las pruebas de regresión y E2E.

---

## 2. Contexto del Problema y Justificación

### 2.1 Planteamiento del Problema
Previamente, los agentes disponían de herramientas atómicas de composición (`tunner_project_new`, `tunner_chords_write`, `tunner_notes_write`, `tunner_harmonize`, `tunner_groove_generate`, `tunner_score_validate`, `tunner_render`), pero carecían de un hilo conductor guiado (prompts MCP) que indicara el orden de ejecución correcto y la gramática de argumentos requerida para componer una pieza completa.

### 2.2 Fundamento Teórico y Orquestación
Los flujos siguen una secuencia determinista basada en el modelo de sesión y resolución de ticks (`PPQ = 960`):
1. **Inicialización:** `tunner_project_new` o `tunner_score_create`.
2. **Escritura armónica / melódica:** `tunner_chords_write` / `tunner_notes_write`.
3. **Harmonización y Grooves:** `tunner_harmonize` / `tunner_groove_generate`.
4. **Validación y Render:** `tunner_score_validate` y `tunner_render` / `tunner_export_*`.

---

## 3. Especificación Funcional de los Prompts

1. **`tunner_compose_song`**:
   - Descripción: "Guía a un agente de IA en la composición integral de una canción paso a paso (forma -> progresión -> melodía -> arreglo -> render) usando el toolset de composición."
   - Argumentos: `title`, `key`, `style`, `measures`, `bpm`.
2. **`tunner_harmonize_melody`**:
   - Descripción: "Guía al agente para leer y validar la melodía activa, aplicar armonización inteligente con `tunner_harmonize`, validar la partitura y renderizar."
   - Argumentos: `harmonyStyle`, `targetInstrument`.
3. **`tunner_hum_to_arrangement`**:
   - Descripción: "Guía la transcripción de un tarareo o pista monofónica, escritura de acordes, armonización, generación de groove rítmico y renderizado."
   - Argumentos: `grooveStyle`, `includeBass`, `includeDrums`.

---

## 4. Diseño Técnico y Conteo de Primitivas

- **Contador de Prompts en el Registro:** El total pasa de `7` a `10` en `NotationEditorMcpModule`, y de `41` a `44` en el servidor E2E global.
- **Perfiles:** Soportados en `_registerPrompts` y expuestos bajo `--toolset=composition`.
