# ADR-0258: Perfil `--toolset=composition` y Herramientas Ergonómicas de Composición MCP

- **Estado:** Accepted
- **Fecha:** 2026-12-03
- **Historia:** `A2-US-6.5 (#363)` (`MCP-16`, `MCP-17`)
- **Decisores:** Tunner Engineering

---

## Contexto

El servidor MCP de Tunner expone por defecto 17 módulos y más de 162 herramientas (~22k tokens en `tools/list`), con ~580 parámetros sin descripción y primitivas de notación acopladas a ticks crudos (`startTick`, `durationTicks`). Esto degrada severamente la precisión y el presupuesto de contexto de agentes LLM al componer música.

---

## Decisión

1. **Soporte de perfiles `--toolset` en CLI y Bootstrap:**
   - Se añade `--toolset=<all|default|composition>` en `bin/tunner_mcp_server.dart` y el parámetro `toolset` en `TunnerMcpBootstrap.createRegistry`.
   - El perfil `composition` registra únicamente las primitivas enfocadas de composición musical (~15 herramientas), manteniendo el perfil `all` (por defecto) con todos los 17 módulos para compatibilidad retroactiva.
2. **Cuatro herramientas ergonómicas sobre `ScoreSession` y `PPQ = 960`:**
   - `tunner_project_new`, `tunner_part_add`, `tunner_notes_write`, `tunner_chords_write`.
   - Se adopta `schemaVersion = 2` (`ticksPerQuarter = 960`) para las partituras creadas con `tunner_project_new`, permitiendo representar con exactitud entera figuras desde redonda hasta fusa/semifusa, puntillos y tuplas (`3:2`, `5:4`, etc.) usando `MusicalDuration` y `TupletRatio`.
   - `tunner_notes_write` avanza automáticamente el cursor rítmico dentro del compás, eliminando el cálculo manual de ticks por parte del agente.
3. **Extensión retrocompatible del dominio `HierarchicalNote` y `HierarchicalScore`:**
   - Se añaden campos opcionales `articulation` y `lyric` en `HierarchicalNote`, y `chordTrack` en `HierarchicalScore`, evitando duplicar modelos de sesión paralelos y preservando undo/redo unificado en `ScoreSession` y exportación MusicXML/MIDI/ABC/PDF.
4. **Esquemas estrictos y auto-descriptivos:**
   - Todas las propiedades del `inputSchema` de las nuevas herramientas usan `camelCase` y poseen `description` no vacía, aplicando validación estricta sin fallbacks silenciosos (`A2-US-6.4`).

---

## Consecuencias

### Positivas
- Reducción de ~90% en el tamaño de `tools/list` bajo `--toolset=composition`.
- Eliminación de errores de aritmética de ticks en agentes LLM y soporte nativo de tuplas, dinámicas, articulaciones, letra y cifrado armónico.
- Compatibilidad total con `ScoreSession` undo/redo, `.tunner` y exportadores existentes.

### Negativas / Mitigaciones
- El perfil completo (`all`) incrementa en 4 herramientas el módulo `notation_editor` (de 19 a 23), requiriendo actualizar el conteo esperado en `test/mcp/modules/mcp_notation_modules_test.dart`.
- Las herramientas legacy en ticks (`tunner_score_insert_note`, etc.) permanecen intactas en `all` para no romper clientes existentes.
