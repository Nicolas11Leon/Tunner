# Plan de Implementación: Armonización, Grooves y Stems Exportables

## Metadatos del Plan

- **ID del Plan:** `PLAN-P6-MCP07-2026-01`
- **Título de la Implementación:** `A2-US-6.6 (#364): Armonización con conducción de voces, generación de grooves y stems exportables`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0259](docs/04_adrs/0259_harmonization_voice_leading_and_grooves.md)
- **Documento Funcional Base:** [DOC_A2_US_6_6_harmonize_and_grooves.md](docs/03_technical_specifications/DOC_A2_US_6_6_harmonize_and_grooves.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Resolver los tres vacíos funcionales de **A2-US-6.6 (`MCP-07`)**:
1. Exponer `tunner_harmonize` con 6 estilos (`chorale`, `block`, `alberti`, `waltz`, `arpeggio`, `bass`) y conducción de voces real.
2. Exponer `tunner_groove_generate` con 5 estilos (`root_fifth`, `walking`, `rock_8`, `bossa`, `waltz`), pista de bajo y batería en canal MIDI 10.
3. Hacer que los stems de `tunner_song_decompose` / `SongDecomposerService` sean fusionables y exportables como partes reales de `ScoreSession`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Motores puros en Dart (`HarmonizationEngine`, `GrooveGeneratorEngine`).
  - `SongDecomposerService.mergeStemsIntoScore`.
  - Soporte de canal MIDI 10 para percusión en `AudioTrack` y `CanonicalMidiExporter`.
  - Registro en `NotationEditorMcpModule` (perfil `all` y `--toolset=composition`).
  - Pruebas automatizadas y documentación canónica.
- **Excluido (Out-of-Scope):**
  - Modificaciones de UI Flutter o widgets de estudio.
  - Cambios en módulos MCP no relacionados con notación/composición.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable (solo para runner de pruebas `flutter test`).
  - Dependencias: Cero paquetes nuevos; 100% Pure Dart usando `core/domain/theory/`.
- **Riesgo Tecnológico:**
  - Ninguna dependencia nativa o FFI nueva.
  - Cero impacto en el bucle de renderizado Flutter.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)
- [x] Escribir el test de reproducción de defectos `test/mcp/a2_us_6_6_harmonize_and_grooves_test.dart` y verificar que falla.
- [x] Implementar `HarmonizationEngine` en `lib/features/harmony_chords/domain/harmonization_engine.dart`.
- [x] Implementar `GrooveGeneratorEngine` en `lib/features/harmony_chords/domain/groove_generator_engine.dart`.
- [x] Añadir `mergeStemsIntoScore` en `SongDecomposerService`, `midiChannel`/`isPercussion` en `AudioTrack` y `percussionStaves` en `CanonicalMidiExporter`.

### Paso 2: Capa de Infraestructura / MCP
- [x] Registrar `tunner_harmonize` y `tunner_groove_generate` en `NotationEditorMcpModule._registerErgonomicCompositionTools`.
- [x] Pasar `percussionStaves` desde `NotationEditorMcpModule._handleExportMidi`.
- [x] Fusionar stems por defecto en `ProjectLibraryMcpModule._handleSongDecompose`.

### Paso 3: Capa de Presentación
- [x] No requerida (out-of-scope).

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Ejecutar `dart format` sobre todos los archivos modificados/creados.
- [x] Ejecutar `flutter analyze --no-pub` hasta 0 errores/warnings.
- [x] Ejecutar `flutter test --no-pub` sobre los suites de prueba relevantes hasta 100% de éxito.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama `audit2/p6/us-6-6-armonizacion-y-generacion-de-grooves`.
- **Mitigación Inmediata:** Reversión atómica de la rama o de los archivos de dominio/MCP añadidos sin afectar el resto de módulos.

---

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido estrictamente a las reglas de [AGENTS.md](AGENTS.md).
- [x] Cero busy-waiting loops.
- [x] Pruebas unitarias e integración pasando al 100%.
- [x] Documentación técnica, caso de uso, plan y ADR redactados.
