# Plan de Implementacion: A2-US-3.1 SpelledPitch y Conversor Canonico Unico

## Metadatos del Plan

- **ID del Plan:** `PLAN-P3-THEORY-2026-331`
- **Título de la Implementación:** Implementación de `SpelledPitch` y consolidación en conversor canónico único nota-MIDI-frecuencia
- **Fase del Proyecto:** `Fase 3 (P3)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR 0225](../04_adrs/0225_pure_theory_core_spelled_pitch_and_canonical_converter.md)
- **Documento Funcional Base:** [DOC_A2_US_3_1_spelled_pitch_and_canonical_converter.md](../03_technical_specifications/DOC_A2_US_3_1_spelled_pitch_and_canonical_converter.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Crear el módulo puro de dominio `lib/core/domain/theory/` con `SpelledPitch` y `PitchConverter` como única fuente de verdad para conversiones nota-MIDI-frecuencia, escribiendo primero las pruebas que reproducen los defectos reportados en Issue #331 (`TH-01`, `TH-03`, `TH-57`, `TH-58`, `TH-54`) y redirigiendo todos los conversores duplicados en `lib/` hacia este núcleo.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):**
  - Documentación técnica, plan de implementación y ADR 0225.
  - Pruebas de reproducción de defectos y suite unitaria en `test/core/domain/theory/a2_us_3_1_spelled_pitch_test.dart`.
  - Núcleo puro en `lib/core/domain/theory/` (`pitch_step.dart`, `pitch_temperament.dart`, `spelled_pitch.dart`, `pitch_converter.dart`, `theory.dart`).
  - Redirección de los 11+ conversores duplicados en `lib/` hacia `PitchConverter` y `SpelledPitch`.
- **Excluido (Out-of-Scope):**
  - Migración de `HierarchicalNote.noteName` de `String` a `SpelledPitch` en `score_tree.dart` y modelo completo de canción (P3.2 / P3.3).
  - Implementación de `Interval`, `Key`, `Scale` y `ChordSymbol` (historias posteriores de P3.1).
  - Cambios de ortografía específica de MusicXML/MIDI roundtrip asignados a Fase P5 (`TH-04`, `TH-23`).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x` (Pure Dart: únicamente `dart:math`).
  - Flutter SDK: Versión estable del proyecto (`flutter analyze --no-pub`, `flutter test --no-pub`).
  - Dependencias de audio / plugins: Cero dependencias externas en `lib/core/domain/theory/`.
- **Riesgo Tecnológico:**
  - ¿Introduce dependencias nativas o FFI? No.
  - ¿Afecta el rendimiento del bucle principal de Flutter? No; operaciones matemáticas $O(1)$ sin asignaciones en rutas calientes de audio.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Documentación, Planificación y Pruebas de Reproducción (TDD)
- [x] Lectura completa de `AGENTS.md` y plantillas canónicas.
- [x] Redacción de `DOC_A2_US_3_1_spelled_pitch_and_canonical_converter.md`, `PLAN_A2_US_3_1_spelled_pitch_and_canonical_converter.md` y `0225_pure_theory_core_spelled_pitch_and_canonical_converter.md`.
- [ ] Creación de `test/core/domain/theory/a2_us_3_1_spelled_pitch_test.dart` reproduciendo los defectos (`C##4`, `Cb4`, `C9`, `C-1`, parseo silencioso a `C4`, discrepancias entre los 11 conversores).

### Paso 2: Capa de Dominio Pura (`lib/core/domain/theory/`)
- [ ] Implementar `PitchStep`, `PitchNotation` e `InvalidPitchFormatException`.
- [ ] Implementar `PitchTemperament` como abstracción pura de tabla de cents sin dependencias hacia `features/`.
- [ ] Implementar `SpelledPitch(step, alter[-2..+2], octave[-1..9])` con validación estricta, `midi`, `frequency({double a4 = 440.0, ...})`, parseo SPN, solfeo latino y alemán (`H`, `B`, `Fis4`, `Es3`) con error explícito.
- [ ] Implementar `PitchConverter` como conversor canónico único nota-MIDI-frecuencia.

### Paso 3: Redirección de Conversores Duplicados en `lib/`
- [ ] Redirigir `CanonicalPitchNotationCodec`, `TunnerDslInterpreter`, `ScorePlaybackCoordinator`, `NoteEntity`, `InstrumentTranspositionService`, `MusicXmlScoreParser`, `MidiScoreParser`, `CanonicalMidiExporter`, `RealSheetMusicPainter`, `CanonicalPdfExporter`, `InstrumentPedagogyAdapterEngine`, `terminalNoteNameToMidi`, `TemperamentEngine` y motores de síntesis/DSP/análisis hacia `PitchConverter` y `SpelledPitch`.
- [ ] Preservar compatibilidad de firmas públicas requeridas por otras historias o actualizar llamadas limpiamente.

### Paso 4: Pruebas, Verificación y Limpieza
- [ ] Ejecución de `flutter analyze --no-pub` verificando 0 issues.
- [ ] Ejecución de `dart format` exclusivamente sobre archivos creados o modificados.
- [ ] Ejecución de `flutter test --no-pub` sobre `test/core/domain/theory/a2_us_3_1_spelled_pitch_test.dart` y todas las suites afectadas (incluidas las pruebas de arquitectura).

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base en `origin/qa` (`8f5a9c2`).
- **Mitigación Inmediata:** Reversión de la rama `audit2/p3/us-3-1-spelledpitch-y-conversor-canonico-unico-notamidifrecuencia` o `git revert` del commit de integración en `qa` sin afectar datos persistidos ni esquemas externos.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md) (Pure Dart en `lib/core/domain/theory/`, cero imports de Flutter/UI/features).
- [ ] Fórmulas matemáticas documentadas conforme a AGENTS §5.3.
- [ ] Pruebas unitarias nuevas y suites afectadas pasando al 100%.
- [ ] `flutter analyze --no-pub` con 0 issues.
- [ ] Documentación técnica, plan y ADR 0225 redactados sin emojis.
