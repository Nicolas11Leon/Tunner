# ADR-0261: Prompts MCP de Flujo Compositivo

- **Estado:** Accepted
- **Fecha:** 2026-12-03
- **Historia:** `A2-US-6.9 (#367)` (`MCP-18`)
- **Decisores:** Tunner Engineering

---

## Contexto

Para que los agentes LLM puedan orquestar una pieza musical completa utilizando las herramientas expuestas en el servidor MCP de Tunner sin requerir intervención humana en cada paso intermedio, se requiere un conjunto estandarizado de prompts de flujo compositivo (`prompts/list` y `prompts/get`).

---

## Decisión

1. **Incorporación de 3 nuevos prompts en `NotationEditorMcpModule`:**
   - `tunner_compose_song`: Flujo completo forma -> progresión -> melodía -> arreglo -> render.
   - `tunner_harmonize_melody`: Flujo de lectura de melodía -> armonización inteligente -> validación -> render.
   - `tunner_hum_to_arrangement`: Flujo de transcripción de tarareo -> acordes -> armonización -> groove rítmico -> render.
2. **Disponibilidad en Toolset de Composición:**
   - Los prompts se registran incondicionalmente en `_registerPrompts`, quedando accesibles tanto en el perfil completo (`--toolset=all`) como en `--toolset=composition`.
3. **Validación y Contadores:**
   - Se actualizan las expectativas de `promptCount` en los tests unitarios y E2E de `NotationEditorMcpModule` (`7` -> `10`) y del servidor global (`41` -> `44`).

---

## Consecuencias

- Los agentes disponen de guías conversacionales robustas y deterministas para tareas complejas de composición.
- Coherencia total entre la especificación de herramientas y los flujos guiados.
