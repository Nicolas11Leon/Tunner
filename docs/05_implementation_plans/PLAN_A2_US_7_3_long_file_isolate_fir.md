# Implementation Plan: PLAN-A2-US-7-3-LONG-FILE-FIR

- **ID del Plan:** `PLAN-A2-US-7-3-LONG-FILE-FIR`
- **Título:** `Plan de Implementación: Transcripción de Archivos Largos con Filtro FIR y a4Ref`
- **Fase del Proyecto:** `Fase 2`
- **Estado:** `Completado`
- **ADR Relacionado:** `ADR-0265`
- **Documento Técnico Base:** `DOC-TUNER-2026-A2-US-7-3`

---

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario
Resolver la historia A2-US-7.3 garantizando análisis completo de archivos largos, pre-filtrado FIR para anti-aliasing, propagación de `a4Ref` y validación estricta de WAV con padding RIFF y chunk `data`.

### 1.2 Límites del Alcance
- **Incluido:** `AudioToScoreTranscriptionEngine`, `UnifiedTranscriptionPipeline`, `CanonicalWavCodec`, `OfflineWavDecoder`, `ImportersOmrMcpModule`, tests unitarios y documentación canónica.
- **Excluido:** Modificación de motores polifónicos externos o sintetizadores de audio en tiempo real.

---

## 2. Plan Paso a Paso de Ejecución

- [x] **Paso 1:** Redacción del test de reproducción de defecto en `test/features/transcription/a2_us_7_3_long_file_isolate_fir_test.dart`.
- [x] **Paso 2:** Eliminación de truncamiento por `maxAnalysisFrames` y uso de salto fijo en motores de transcripción.
- [x] **Paso 3:** Implementación del filtro FIR anti-aliasing previo al diezmado.
- [x] **Paso 4:** Propagación de `a4Ref` en la cadena y módulo MCP.
- [x] **Paso 5:** Verificación de pruebas (todas pasadas con éxito al 100%).
- [x] **Paso 6:** Redacción de la documentación canónica completa.
