# Plan de Implementación: Detección de Onsets y Segmentación con Re-articulación

## Metadatos del Plan

- **ID del Plan:** `PLAN-P7-TRANSCRIPTION-2026-7-1`
- **Título de la Implementación:** `Detección de Onsets por Spectral Flux + Caída de Energía y Pipeline Unificado`
- **Fase del Proyecto:** `Fase 7 (Audit 2 - A2-US-7.1)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0262](../04_adrs/0262_unified_onset_spectral_flux_pipeline.md)
- **Documento Funcional Base:** [DOC_A2_US_7_1_onset_detection_rearticulation.md](../03_technical_specifications/DOC_A2_US_7_1_onset_detection_rearticulation.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Unificar los transcriptores de audio WAV y vocales detrás de un único pipeline determinista en dominio Pure Dart con detección de onsets (Spectral Flux + caída de energía), garantizando la segmentación correcta de notas repetidas con re-articulación y evitando la pérdida de notas cortas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/transcription/domain/onset_detector.dart`
  - `lib/features/transcription/domain/unified_transcription_pipeline.dart`
  - `lib/features/transcription/domain/audio_to_score_transcription_engine.dart`
  - `lib/features/transcription/domain/live_transcription_engine.dart`
  - `lib/features/practice_recorder/domain/multitrack_session_entity.dart` (`TimedPitchSample` con `energyRms` e `isOnset` opcionales)
  - `lib/features/tuner/domain/offline_pitch_contour_analyzer.dart`
  - `lib/features/vocal_autotune/domain/vocal_score_converter.dart`
  - `lib/mcp/modules/importers_omr_mcp_module.dart`
  - `lib/mcp/modules/autotune_metronome_mcp_module.dart`
  - `test/features/transcription/a2_us_7_1_onset_detection_rearticulation_test.dart`
- **Excluido (Out-of-Scope):**
  - Transcripción polifónica (`PolyphonicTranscriptionEngine`).
  - Cambios de UI o widgets Flutter.

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK / Flutter SDK instalados en el entorno del proyecto (sin nuevas dependencias en `pubspec.yaml`).
  - Reutilización de `Radix2FftEngine`, `McleodPitchMethod`, `OfflineWavDecoder`, `RhythmicQuantizer`, `NoteEntity`, `HierarchicalScore`.
- **Riesgo Tecnológico:**
  - No introduce dependencias nativas ni FFI.
  - Pure Dart con complejidad acotada; compatible con ejecución en Isolates y pruebas headless.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 0: Prueba de Reproducción del Defecto (TDD)
- [x] Crear `test/features/transcription/a2_us_7_1_onset_detection_rearticulation_test.dart` reproduciendo:
  1. Fusión de notas `C4` repetidas en `AudioToScoreTranscriptionEngine` / `VocalScoreConverter` / `LiveTranscriptionEngine`.
  2. Divergencia entre `tunner_transcribe_wav` y `tunner_vocal_wav_to_score`.
  3. Pérdida de notas cortas (~70 ms).
- [x] Verificar que la prueba falla antes de aplicar la corrección.

### Paso 1: Capa de Dominio (OnsetDetector y UnifiedTranscriptionPipeline)
- [ ] Implementar `OnsetDetector` con Spectral Flux (vía `Radix2FftEngine`) + caída de energía RMS y re-ataque.
- [ ] Implementar `UnifiedTranscriptionPipeline` unificando extracción MPM, segmentación con re-articulación y cuantización rítmica.
- [ ] Extender `TimedPitchSample` con `energyRms` e `isOnset` retrocompatibles.
- [ ] Actualizar `AudioToScoreTranscriptionEngine`, `VocalScoreConverter`, `OfflinePitchContourAnalyzer` y `LiveTranscriptionEngine`.

### Paso 2: Capa MCP (Paridad `tunner_transcribe_wav` y `tunner_vocal_wav_to_score`)
- [ ] Alinear `importers_omr_mcp_module.dart` y `autotune_metronome_mcp_module.dart` sobre el pipeline unificado.

### Paso 3: Pruebas, Verificación y Limpieza
- [ ] Ejecutar `dart format` sobre archivos modificados/creados.
- [ ] Ejecutar `flutter analyze --no-pub` (0 errores).
- [ ] Ejecutar `flutter test --no-pub` sobre la suite de transcripción, `vocal_score_converter_test.dart` y `mcp_notation_modules_test.dart`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama `audit2/p7/us-7-1-deteccion-de-onsets-y-segmentacion-con`.
- **Mitigación Inmediata:** Reversión con `git revert` en caso de regresión en las suites de transcripción o MCP.

---

## 5. Criterios de Aceptación (Definition of Done)
- [ ] Código adherido estrictamente a [AGENTS.md](../../AGENTS.md).
- [ ] Cero errores de `flutter analyze --no-pub`.
- [ ] Pruebas unitarias e integración pasando al 100%.
- [ ] Documentación técnica, caso de uso y ADR completos en `docs/`.
