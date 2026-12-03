# Especificación Técnica: Toolset de Composición Musical (`A2-US-6.5`)

---

## Metadatos del Documento

- **ID del Documento:** `DOC-MCP-2026-65`
- **Título Oficial:** `Toolset de Composición: Proyecto, Partes, Notas y Cifrado (MCP-16, MCP-17)`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Global (Audit 2 - Phase 6)`
- **Autor / Revisor Principal:** `Tunner Engineering`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define el perfil de herramientas `--toolset=composition` y cuatro herramientas ergonómicas de composición musical (`tunner_project_new`, `tunner_part_add`, `tunner_notes_write` y `tunner_chords_write`) sobre `ScoreSession` y la validación estricta de `A2-US-6.4`. El objetivo es eliminar la sobrecarga de contexto (~22k tokens, 162+ herramientas y 580 parámetros sin descripción en `tools/list`) y eliminar la fricción del cálculo manual de ticks para agentes de IA compositores.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. El catálogo completo de Tunner MCP expone más de 162 herramientas (~22k tokens en `tools/list`), saturando la ventana de contexto de los modelos de lenguaje cuando solo necesitan componer música.
2. Las herramientas heredadas de notación (`tunner_score_insert_note`, `tunner_score_compose_measures`) exigen `startTick` y `durationTicks` en unidades internas y carecen de descripciones (`description`) en sus propiedades de esquema JSON.
3. No existían primitivas ergonómicas unificadas para declarar partes instrumentales con nombre, articulaciones, letra silábica (`lyric`) y cifrado armónico (`ChordTrack`) en `ScoreSession`.

### 2.2 Fundamento Teórico / Musical
Las nuevas herramientas operan en la resolución canónica de la partitura **PPQ = 960** (`schemaVersion = 2`, `theory.ppq = 960`), permitiendo expresar figuras rítmicas estándar y grupos irregulares sin error de redondeo:

$$\text{baseTicks}(d) = \frac{4 \cdot \text{PPQ}}{d} = \frac{3840}{d}, \quad d \in \{1, 2, 4, 8, 16, 32, 64, 128\}$$

$$\text{dottedTicks} = \text{baseTicks} \cdot \frac{2^{\text{dots}+1} - 1}{2^{\text{dots}}}, \quad \text{dots} \in \{0, 1, 2\}$$

$$\text{ticks} = \text{dottedTicks} \cdot \frac{n_{\text{normal}}}{n_{\text{actual}}}$$

Por ejemplo, en `PPQ = 960`:
- Negra (`quarter`): $960$ ticks.
- Negra con puntillo (`quarter`, `dots: 1`): $1440$ ticks.
- Tresillo de corchea (`eighth`, `tuplet: {actualNotes: 3, normalNotes: 2}`): $480 \cdot \frac{2}{3} = 320$ ticks exactos.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01 (Perfil `--toolset=composition`):**
  - `bin/tunner_mcp_server.dart` acepta `--toolset=<perfil>` y `--toolset <perfil>` (`all`, `default`, `composition`). Por defecto es `all`.
  - `TunnerMcpBootstrap.createRegistry(..., toolset: ...)` soporta `toolset` (`'all'`, `'default'`, `'composition'`).
  - En modo `composition`, se registran únicamente primitivas base de diagnóstico (`tunner://server/status`, `tunner_server_health`), recursos de partitura (`tunner://score/active`, `tunner://score/history/status`, `tunner://score/time-signatures`) y el conjunto enfocado de herramientas de composición (~15 herramientas en lugar de 162+).

- **REQ-02 (`tunner_project_new`):**
  - Crea un nuevo proyecto en `ScoreSession` con `schemaVersion = 2` (`ticksPerQuarter = 960`), inicializando `HierarchicalScore` y `SongPackage`.
  - Parámetros `camelCase` con `description` no vacía: `scoreId`, `title` (requerido), `composer`, `bpm` (`[20, 300]`), `timeSignature`, `keySignatureFifths` (`[-7, 7]`), `measureCount` (`[1, 512]`), `staffCount` (`[1, 16]`), `genre`, `difficulty`, `parts`.

- **REQ-03 (`tunner_part_add`):**
  - Agrega una parte instrumental al proyecto activo (`SongPackage.tracks` + pentagrama asociado en `HierarchicalScore`), rellenando silencios de compás completo en los compases existentes para preservar `isValidMeasure == true`.
  - Parámetros `camelCase` con `description` no vacía: `partId`, `name` (requerido), `instrument`, `clef` (`treble`, `bass`, `alto`, `tenor`, `percussion`), `volume`.

- **REQ-04 (`tunner_notes_write`):**
  - Escribe secuencialmente una lista de notas/acordes/silencios en un compás y parte/pentagrama/voz sin requerir cálculo manual de ticks.
  - Soporta `duration` (`whole`, `half`, `quarter`, `eighth`, `16th`, `32nd`, `64th`), `dots` (`0..2`), `tuplet` (`{actualNotes, normalNotes}`), `dynamic` (`ppp..fff`, `sfz`, `fp`), `articulation` (`staccato`, `tenuto`, `accent`, `marcato`, `staccatissimo`, `fermata`, `legato`), `lyric`, `tieStart`, `tieStop`, `pitch` / `pitches`.
  - Si `fillRests` es `true` (por defecto), completa el espacio restante del compás con un silencio para mantener la validez métrica.

- **REQ-05 (`tunner_chords_write`):**
  - Escribe símbolos de cifrado armónico (`ChordSymbol.parse`) en el `ChordTrack` de `HierarchicalScore` por índice de compás (`measureIndex`).

- **REQ-06 (Esquemas Auto-Descriptivos y `camelCase`):**
  - Cada propiedad (incluyendo objetos anidados) en `inputSchema` de las 4 nuevas herramientas DEBE tener `description` no vacía y nombre en `camelCase`.

### 3.2 Casos de Borde y Condiciones de Error (A2-US-6.4)
- Toolset desconocido en CLI o `TunnerMcpBootstrap`: error inmediato (`McpException` / `ArgumentError`).
- Pitch inválido (`"XYZ"`, `"C9"`, `"Fx4"`): rechazado por `SpelledPitch.parse` sin fallback a `C4`.
- Duración o tupla inválida o inexacta en PPQ 960: rechazada explícitamente.
- Desbordamiento de compás (`cursor > expectedTotalTicks`): rechazado sin truncamiento silencioso.
- Dinámica, articulación, clave, género, dificultad o cifrado armónico inválido: rechazado sin fallback.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (`lib/features/sheet_music/domain/score_tree.dart`)
- `HierarchicalNote` incorpora campos opcionales inmutables `articulation` (`String?`) y `lyric` (`String?`), serializados en `toMap()`/`fromMap()` con compatibilidad retroactiva total.
- `HierarchicalScore` incorpora campo opcional inmutable `chordTrack` (`theory.ChordTrack?`), serializado en `toMap()`/`fromMap()` y preservado en `copyWith()`.

### 4.2 Capa MCP (`lib/mcp/`)
- `NotationEditorMcpModule` implementa las 4 nuevas herramientas y el método `registerCompositionToolset(McpRegistry)`.
- `ProjectLibraryMcpModule` expone `registerCompositionToolset(McpRegistry)` con `tunner_project_save` y `tunner_project_load`.
- `TunnerMcpBootstrap` coordina el perfil `toolset` (`'all'` vs `'composition'`).
- `bin/tunner_mcp_server.dart` parsea `--toolset=<perfil>` y lo inyecta en `TunnerMcpBootstrap.createRegistry`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Reducción de tokens en `tools/list`:** De ~162 herramientas (~22k tokens) a ~15 herramientas (~90% de reducción) en `--toolset=composition`.
- **Complejidad:** $O(N)$ lineal respecto al número de notas escritas en el compás; cero busy-waiting.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] `test/mcp/a2_us_6_5_composition_toolset_test.dart`: reproducción del defecto, validación de esquema (`description` y `camelCase`), validación estricta y flujo completo de composición de canción vía MCP.
- [x] `test/mcp/modules/mcp_notation_modules_test.dart`: actualización de conteos del perfil completo.
- [x] `test/mcp/e2e/tunner_mcp_server_e2e_test.dart`: validación E2E del servidor completo.
- [x] `flutter analyze --no-pub`: 0 errores / 0 advertencias.

---

## 7. Referencias Técnicas y Bibliografía

1. `AGENTS.md` — Constitución del proyecto Tunner.
2. `DOC_A2_US_6_3_score_session_multi_score_undo_redo.md` — Gestión centralizada de `ScoreSession`.
3. `DOC_A2_US_6_4_strict_validation.md` — Validación estricta sin fallbacks silenciosos.
4. `packages/tunner_core/lib/musical_duration.dart` — Resolución métrica `PPQ = 960`.
