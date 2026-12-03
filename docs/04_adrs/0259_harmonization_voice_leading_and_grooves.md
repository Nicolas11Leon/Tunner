# ADR-0259: Armonización con Conducción de Voces, Generación de Grooves y Fusión de Stems

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Historia Relacionada:** A2-US-6.6 (#364) — `MCP-07`
- **Módulos Afectados:** `lib/features/harmony_chords/domain/`, `lib/features/song_library/domain/`, `lib/features/mixer/domain/`, `lib/features/universal_importer/domain/`, `lib/mcp/modules/`

---

## Contexto

El servidor MCP de Tunner (`tunner_mcp_server`) permite crear partituras polifónicas y descomponer melodías mediante `tunner_song_decompose`, pero presentaba tres limitaciones estructurales:
1. `tunner_song_decompose` almacenaba los stems (`harmony_stem`, `bass_stem`, `rhythm_stem`) en `SongPackage.stemScores` sin fusionarlos en el `HierarchicalScore` activo de `ScoreSession`, impidiendo su exportación multi-parte a MusicXML, MIDI SMF Format 1, ABC y PDF.
2. No existía un motor de armonización algorítmica con reglas reales de conducción de voces (contrapunto SATB, evitación de quintas y octavas paralelas, resolución de sensible y restricción estricta de tesituras).
3. No existía un generador idiomático de grooves rítmico-armónicos (bajo + batería en canal MIDI 10 según el estándar General MIDI).

## Decisión

1. **Motores Puros en Dart en la Capa de Dominio:**
   - Implementar `HarmonizationEngine` con estilos `chorale` (SATB), `block`, `alberti`, `waltz`, `arpeggio` y `bass`, utilizando evaluación combinatoria con programación dinámica / puntuación de transiciones para evitar quintas y octavas paralelas, resolver la sensible al grado tónico cuando aplica y garantizar rangos vocales/instrumentales válidos sin cruce de voces.
   - Implementar `GrooveGeneratorEngine` con estilos `root_fifth`, `walking`, `rock_8`, `bossa` y `waltz`, generando una pista de bajo en registro grave y una pista de percusión mapeada a `GmPercussionMap` en el **canal MIDI 10** (índice 0-based `9`).
2. **Fusión de Stems en `ScoreSession` y Canal 10 en `CanonicalMidiExporter`:**
   - Añadir `SongDecomposerService.mergeStemsIntoScore(SongPackage)` para consolidar los stems en un único `HierarchicalScore` multi-pentagrama (`staff = 1..N`) y activar la fusión por defecto en `tunner_song_decompose`.
   - Extender `AudioTrack` con `midiChannel` e `isPercussion` (retrocompatibles) y actualizar `CanonicalMidiExporter` para asignar el canal MIDI 10 (`9`) a cualquier pentagrama de percusión en SMF Format 1.
3. **Exposición MCP Dual (`all` y `--toolset=composition`):**
   - Registrar `tunner_harmonize` y `tunner_groove_generate` dentro de `_registerErgonomicCompositionTools` en `NotationEditorMcpModule`, haciéndolas disponibles tanto en el perfil completo como en `--toolset=composition`.

## Consecuencias

- **Positivas:** Todas las composiciones armonizadas, grooves y canciones descompuestas son inmediatamente inspeccionables (`tunner_get_measure`) y exportables en MusicXML, MIDI Format 1 (con batería real en canal 10), ABC y PDF sin dependencias externas ni latencia de red.
- **Negativas / Trade-offs:** El conteo total de herramientas MCP aumenta en +2 (de 169 a 171 en perfil completo, y de 16 a 18 en `--toolset=composition`, manteniéndose dentro del límite `<= 20` del perfil enfocado).
