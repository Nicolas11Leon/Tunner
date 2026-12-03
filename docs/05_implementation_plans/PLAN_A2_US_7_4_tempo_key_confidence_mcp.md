# Plan de Implementación: A2-US-7.4 Estimación de Tempo, Tonalidad, Confianza por Nota y Tool MCP

## Metadatos del Plan

- **ID del Plan:** `PLAN-F7-TRANSCRIPTION-2026-7-4`
- **Título de la Implementación:** `Estimación automática de tempo, tonalidad, confianza por nota y tool MCP tunner_transcribe_audio`
- **Fase del Proyecto:** `Fase 7 (Audit 2)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0266](../04_adrs/0266_tempo_key_confidence_and_transcribe_mcp.md)
- **Documento Funcional Base:** [DOC_A2_US_7_4_tempo_key_confidence_mcp.md](../03_technical_specifications/DOC_A2_US_7_4_tempo_key_confidence_mcp.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Dotar a `UnifiedTranscriptionPipeline` de estimación automática de tempo (`estimatedBpm`), estimación de tonalidad (`estimatedKey`), puntuación de confianza por nota (`confidence` y `uncertainSpans`) y perfiles `TranscriptionSourceMode` (`voice`, `hum`, `whistle`, `instrument`), exponiendo todo en la herramienta MCP `tunner_transcribe_audio`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/transcription/domain/unified_transcription_pipeline.dart`
  - `lib/mcp/modules/importers_omr_mcp_module.dart`
  - `lib/mcp/tunner_mcp_bootstrap.dart`
  - `test/features/transcription/a2_us_7_4_tempo_key_confidence_mcp_test.dart`
- **Excluido (Out-of-Scope):**
  - Cambios en UI Flutter o motores polifónicos.
  - Modificaciones a `tunner_transcribe_wav` más allá de compatibilidad.

---

## 2. Análisis de Dependencias y Tecnologías

- **SDK:** Dart / Flutter estable del repositorio, 100% Pure Dart en dominio y MCP.
- **Riesgo Tecnológico:** Bajo. No introduce dependencias externas ni FFI.

---

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Pruebas TDD (Test Primero)
- [x] Crear `test/features/transcription/a2_us_7_4_tempo_key_confidence_mcp_test.dart` reproduciendo la ausencia de `estimatedBpm`, `estimatedKey`, `confidence`, `uncertainSpans`, `TranscriptionSourceMode` y `tunner_transcribe_audio`.

### Paso 2: Capa de Dominio (`UnifiedTranscriptionPipeline`)
- [ ] Definir `TranscriptionSourceMode`, `TranscriptionSourceProfile` y `UncertainTranscriptionSpan`.
- [ ] Extender `UnifiedPitchFrame` (campo `clarity`), `UnifiedTranscriptionSegment` (`confidence`, `isUncertain`, `uncertaintyReason`) y `UnifiedTranscriptionResult` (`estimatedBpm`, `estimatedKey`, `averageConfidence`, `uncertainSpans`, `mode`, `summary`).
- [ ] Implementar estimación de tempo IOI, estimación tonal Krumhansl-Schmuckler y cálculo de confianza por nota.

### Paso 3: Capa MCP (`ImportersOmrMcpModule` y `TunnerMcpBootstrap`)
- [ ] Implementar `tunner_transcribe_audio` con esquema camelCase y descripciones completas.
- [ ] Registrar `tunner_transcribe_audio` tanto en el perfil por defecto como en `--toolset=composition`.

### Paso 4: Verificación y Limpieza
- [ ] `dart format` solo sobre archivos modificados/creados.
- [ ] `flutter analyze --no-pub` sin issues.
- [ ] `flutter test --no-pub test/features/transcription/ test/mcp/` 100% en verde.

---

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** Commit base `b2e7c2c` en la rama `audit2/p7/us-7-4-estimacion-de-tempo-y-tonalidad-con`.
- **Mitigación Inmediata:** Reversión del commit único de la historia A2-US-7.4.

---

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido a [AGENTS.md](../../AGENTS.md).
- [ ] Cero busy-waiting loops.
- [ ] Pruebas pasando al 100% en `test/features/transcription/` y `test/mcp/`.
- [ ] Documentación técnica, caso de uso, ADR y plan redactados.
