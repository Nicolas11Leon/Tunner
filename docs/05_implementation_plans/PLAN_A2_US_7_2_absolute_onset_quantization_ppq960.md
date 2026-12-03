# Plan de Implementacion: Cuantizacion por Onsets Absolutos sobre PPQ 960 con Tresillos

## Metadatos del Plan

- **ID del Plan:** `PLAN-F2-TRANSCRIPTION-2026-A2-US-7-2`
- **Titulo de la Implementacion:** `Cuantizacion por Onsets Absolutos sobre PPQ 960, Ligaduras Multi-Compas, Tresillos y Correccion de dt`
- **Fase del Proyecto:** `Fase 2 (Auditoria 2)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [0264_absolute_onset_quantization_ppq960_triplets.md](../04_adrs/0264_absolute_onset_quantization_ppq960_triplets.md)
- **Documento Funcional Base:** [DOC_A2_US_7_2_absolute_onset_quantization_ppq960.md](../03_technical_specifications/DOC_A2_US_7_2_absolute_onset_quantization_ppq960.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Eliminar la deriva acumulada, el tope de 16 semicorcheas y el bug de asignacion de `dt` en el subsistema de transcripcion, migrando el cuantizador y el pipeline unificado a onsets absolutos sobre `PPQ = 960` con ligaduras y tresillos opcionales.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/sheet_music/domain/score_tree.dart` (`isTiedToNext`, `tiedFromPrevious`).
  - `lib/features/score_editor/domain/score_editor_domain.dart` (`tieStop` en `insertOrUpdateNote`).
  - `lib/features/transcription/domain/live_transcription_engine.dart` (`RhythmicQuantizer`, `LiveTranscriptionEngine`).
  - `lib/features/transcription/domain/unified_transcription_pipeline.dart`.
  - `lib/features/transcription/domain/audio_to_score_transcription_engine.dart`.
  - `lib/features/vocal_autotune/domain/vocal_score_converter.dart` (preservacion de escala v1 por defecto).
  - `test/features/transcription/a2_us_7_2_absolute_onset_quantization_ppq960_test.dart`.
- **Excluido (Out-of-Scope):**
  - Cambios en UI de partitura o `CustomPainter`.
  - Cambios en `PolyphonicTranscriptionEngine` fuera de los helpers compartidos en `RhythmicQuantizer`.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` / Flutter estable del workspace.
  - Pure Dart en `lib/features/transcription/domain/` (sin dependencias de Flutter ni I/O).
- **Riesgo Tecnologico:**
  - Introduce dependencias nativas o FFI: No.
  - Afecta el rendimiento del bucle principal de Flutter: No.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Reproduccion del Defecto (Test First)
- [ ] Escribir `test/features/transcription/a2_us_7_2_absolute_onset_quantization_ppq960_test.dart` cubriendo deriva acumulada, figuras > 16 semicorcheas con ligaduras, tresillos `320/160` y asignacion de `dt` al estado previo.
- [ ] Verificar que el test falla antes de modificar el codigo de produccion.

### Paso 2: Capa de Dominio (Entidades y Cuantizador PPQ 960)
- [ ] Agregar `isTiedToNext` y `tiedFromPrevious` a `HierarchicalNote` y `tieStop` a `ScoreEditorOperations.insertOrUpdateNote`.
- [ ] Implementar `quantizeAbsoluteTick960`, `decomposeDuration960` y `quantizeDuration960(..., allowTriplets)` sin tope de 3840 en `RhythmicQuantizer`.
- [ ] Corregir asignacion de `dtMs` al estado previo en `LiveTranscriptionEngine.processPitchFrame` y soportar PPQ 960 + ligaduras en `_finalizeSpan`.

### Paso 3: Pipeline Unificado y Motor Audio-to-Score
- [ ] Actualizar `UnifiedTranscriptionPipeline._quantizeSegmentsToMeasures` para cuantizar por onsets/offsets absolutos en PPQ 960 con `allowTriplets` opcional y ligaduras intra/inter-compas.
- [ ] Actualizar `AudioToScoreTranscriptionEngine` para exponer `allowTriplets` y usar PPQ 960 tambien en el respaldo polifonico.
- [ ] Mantener compatibilidad de `VocalScoreConverter` en `ticksPerQuarter = 4`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format` sobre todos los archivos modificados.
- [ ] Ejecutar `flutter analyze --no-pub` hasta 0 errores/advertencias.
- [ ] Ejecutar `flutter test --no-pub test/features/transcription/` hasta 100% de exito.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de la rama `audit2/p7/us-7-2-cuantizacion-por-onsets-absolutos-sobre-ppq`.
- **Mitigación Inmediata:** Reversion atomica del commit en el worktree `/tmp/tunner-wt-7-2`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a las reglas de [AGENTS.md](AGENTS.md).
- [ ] Cero busy-waiting loops.
- [ ] Pruebas unitarias pasando al 100%.
- [ ] Documentacion tecnica, caso de uso, ADR y plan redactados.
