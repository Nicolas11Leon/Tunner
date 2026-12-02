# ADR 0224: Suite Multi-Instrumento GarageBand (Piano, Bajo, Bateria) y Modulos MCP Dedicados

- **Estado:** Aceptado
- **Fecha:** 2026-12-02
- **Autores:** Tunner Core Engineering
- **Relacionado con:** `UC-110`, `ADR 0216`

---

## 1. Contexto

Tras validar el patron de `GuitarStudioEngine` + `GuitarMcpModule` + `GuitarGarageBandStudioWidget`, el proyecto requiere extender la misma arquitectura limpia a los tres pilares restantes de una banda base: **Piano**, **Bajo** y **Bateria**, manteniendo ejecucion 100% offline, Pure Dart en dominio y pruebas reales sin datos fabricados.

---

## 2. Decision

1. **Motores Pure Dart independientes por instrumento:**
   - `PianoStudioEngine` (`lib/features/instrument/domain/piano_studio_engine.dart`)
   - `BassStudioEngine` (`lib/features/instrument/domain/bass_studio_engine.dart`)
   - `DrumsStudioEngine` (`lib/features/instrument/domain/drums_studio_engine.dart`)
   Cada motor incluye resolucion teorica (voicings/inversiones/grooves/rejilla de 16 pasos), sintesis DSP offline (`Float32List` + WAV PCM16) y generacion de `MeasureEntity` validos (`isValidMeasure == true`).
2. **Modulos MCP dedicados (`expectedModuleCount = 21`):**
   - `PianoMcpModule` (`moduleName => 'piano'`, `tunner://piano/chords`, tools `piano.get_chord_voicing`, `piano.comp_to_score`, `piano.synthesize_chord_wav`)
   - `BassMcpModule` (`moduleName => 'bass'`, `tunner://bass/grooves`, tools `bass.get_scale_positions`, `bass.groove_to_score`, `bass.synthesize_groove_wav`)
   - `DrumsMcpModule` (`moduleName => 'drums'`, `tunner://drums/kit`, tools `drums.get_groove_pattern`, `drums.pattern_to_score`, `drums.synthesize_pattern_wav`)
3. **Widgets Interactivos en Presentacion:**
   - `PianoGarageBandStudioWidget`, `BassGarageBandStudioWidget` y `DrumsGarageBandStudioWidget` en `lib/features/instrument/presentation/`.

---

## 3. Consecuencias

- **Positivas:** Arquitectura uniforme y extensible para futuros instrumentos (vientos, cuerdas frotadas, percusion latina); cobertura MCP completa por instrumento sin acoplar UI con dominio.
- **Negativas / Trade-offs:** Incremento controlado de modulos en `TunnerMcpBootstrap` (18 -> 21), mitigado mediante pruebas automatizadas de registro y descubrimiento en `test/mcp/`.
