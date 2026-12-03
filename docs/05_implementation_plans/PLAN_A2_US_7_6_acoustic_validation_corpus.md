# Implementation Plan: A2-US-7.6 Acoustic Validation Corpus & CI Gate

- **ID del Plan:** `PLAN-F7-TRANSCRIPTION-2026-076`
- **Título de la Implementación:** `Corpus de validación acústica (20 sintéticos + 10 tarareos reales, Spike 005, CI gate F1 >= 0.90 y pitch >= 95%)`
- **Fase del Proyecto:** `Fase 7 (A2-US-7.6)`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0267_acoustic_validation_corpus_ci_gate.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_7_6_acoustic_validation_corpus.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Crear un corpus determinista integrado de 30 señales de prueba acústica (20 sintéticas variadas y 10 tarareos vocales realistas con armónicos, formantes y vibrato) para ejecutar `UnifiedTranscriptionPipeline` en modos `instrument` y `hum`, midiendo de forma objetiva y automatizada:
1. **Onset F1-score** ($\ge 0.90$ con tolerancia $\pm 50\text{--}65\text{ ms}$).
2. **Pitch accuracy** ($\ge 95\%$ con tolerancia $\pm 50\text{ cents}$).
3. **Rhythmic / duration accuracy** ($\ge 90\%$).
Y asegurar un CI Gate estricto en pruebas automatizadas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Generador determinista de señales acústicas sintetizadas y tarareadas en `test/features/transcription/corpus/`.
  - Archivo de prueba integral `test/features/transcription/a2_us_7_6_acoustic_validation_corpus_test.dart`.
  - Documentación completa: Spike 005, caso de uso 252, especificación técnica, ADR 0267 y este plan.
- **Excluido (Out-of-Scope):**
  - Dependencias externas en red o archivos binarios WAV externos frágiles.
  - Modificación del motor central de transcripción (se valida contra el pipeline existente).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Dart 3.11+, Flutter test framework.
- **Riesgo Tecnológico:** Cero dependencias externas. Generación PCM matemática pura con envolventes ADSR, armónicos de voz y ruido gaussiano determinista.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

- **Paso 1:** Implementar el generador de corpus acústico determinista en `test/features/transcription/corpus/acoustic_validation_corpus.dart`.
- **Paso 2:** Crear la suite de pruebas `test/features/transcription/a2_us_7_6_acoustic_validation_corpus_test.dart` con evaluación de F1, pitch accuracy y asserts estrictos de CI Gate ($\text{F1} \ge 0.90$, $\text{Pitch} \ge 95\%$).
- **Paso 3:** Redactar la documentación canónica requerida (Spike 005, UC 252, Spec, ADR y Plan).
- **Paso 4:** Verificar con `flutter analyze --no-pub` y `flutter test`.

---

## 4. Criterios de Aceptación (Definition of Done)
- [x] 20 sintéticos y 10 tarareos reales procesados exitosamente por `UnifiedTranscriptionPipeline`.
- [x] Onset F1 $\ge 0.90$ y Pitch Accuracy $\ge 95\%$ validados en test de integración.
- [x] Cero errores de análisis linter.
- [x] Documentación completa en `docs/`.
