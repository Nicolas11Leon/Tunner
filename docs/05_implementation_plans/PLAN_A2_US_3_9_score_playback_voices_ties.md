# Plan de Implementación: A2-US-3.9 Reproducción de Partitura con Códec Canónico y Registro de Voces

- **ID del Plan:** `PLAN-FASE3-SHEET-MUSIC-2026-39`
- **Título de la Implementación:** `Reproducción de Partitura con Códec Canónico, Registro de Voces, Ligaduras y Dinámica`
- **Fase del Proyecto:** `Fase 3`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0234_score_playback_canonical_codec_and_voice_registry.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_3_9_score_playback_voices_ties.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Corregir los defectos críticos en `ScorePlaybackCoordinator`:
- Conversión MIDI precisa para alteraciones complejas (`Cb4 -> 59`, `B#3 -> 60`).
- Fusión de notas ligadas (`isTied`) para evitar re-articulaciones.
- Conteo de referencias y aislamiento de voces por `(voice, midiPitch)` en el pool polifónico.
- Dinámica expresiva reflejada en la velocidad (`velocity`) de nota.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** `ScorePlaybackCoordinator`, pruebas unitarias e integración en `test/features/sheet_music/a2_us_3_9_score_playback_voices_and_ties_test.dart`, documentación técnica y ADR.
- **Excluido:** Modificación de exportadores MIDI externos o renderizadores visuales de partitura.

---

## 2. Análisis de Dependencias y Tecnologías

- **Dart SDK:** `^3.11.x`
- **Flutter SDK:** Canal estable oficial.
- **Dependencias:** `PolyphonicVoicePool`, `PitchConverter`, `SpelledPitch`.
- **Riesgo Tecnológico:** Cero FFI nuevo, cero busy-waiting.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

- [x] Paso 1: Redacción de pruebas unitarias que reproducen los fallos (`Cb4`, `B#3`, ligaduras, unísonos cross-voice y velocity fija) en `test/features/sheet_music/a2_us_3_9_score_playback_voices_and_ties_test.dart`.
- [x] Paso 2: Implementación de la corrección en `ScorePlaybackCoordinator` utilizando `PitchConverter`, conteo de referencias y manejo de ligaduras.
- [x] Paso 3: Ejecución y verificación exitosa de las pruebas.
- [x] Paso 4: Redacción de documentación técnica y ADR.
