# Especificación QA-01: progresión de práctica lenta (paso 47)

- **ID del Documento:** DOC-QA01-2026-047
- **Título Oficial:** Cobertura de evaluación de pasadas de práctica lenta
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo (Executive Summary)

La progresión de práctica lenta se basa en calificar pasadas completas de la partitura: solo tres pasadas limpias consecutivas elevan la velocidad, mientras que una pasada inválida o incompleta reinicia la racha. El controlador que implementa esta regla no tenía cobertura directa en LCOV.

Esta tranche verificará el conteo de notas esperadas, la validación del reporte y los cambios de BPM, sin modificar producción ni evaluación acústica.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV oficial del PR #1057 reporta `slow_practice_session_controller.dart` en 0/23 líneas. El controlador compara las notas no ligadas y no silencios de la partitura con las evaluaciones observadas; luego actualiza `SlowPracticeProgression` y aplica el nuevo BPM cuando cambia la etapa.

### 2.2 Fundamento Teórico / Físico / Musical

No se añade algoritmo de análisis de tono. La progresión usa porcentajes discretos definidos en dominio (60%, 70%, 80%, 90%, 100%) y exige tres pasadas limpias por etapa. El umbral del reporte y la cobertura de notas se verifican con valores de prueba controlados.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Sin progresión activa, el reporte no cambia BPM ni crea estado de progresión.
- **REQ-02:** Un reporte limpio debe contener una evaluación por cada nota esperada no ligada y no silencio, con todos los aciertos y puntaje global mínimo 90.
- **REQ-03:** Tres pasadas limpias consecutivas avanzan exactamente una etapa y publican el BPM nuevo.
- **REQ-04:** Reporte nulo, inválido, vacío, nota faltante, conteo de aciertos incompleto o puntaje bajo no avanzan la etapa.
- **REQ-05:** Una pasada fallida reinicia la racha de éxitos.

### 3.2 Casos de Borde y Condiciones de Error

Se cubren partitura sin notas esperadas, reporte nulo, reporte perfecto, evaluación de nota ausente y evaluación duplicada. Los callbacks de BPM solo deben emitirse al cambiar el valor.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se usan `PracticeReportEntity`, `NoteEvaluationEntity` y `SlowPracticeProgression` existentes.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Se construye `TunerVmContext` con valores locales; no se accede a micrófono, metrónomo ni persistencia externa.

### 4.3 Capa de Presentación (Presentation Layer)

La prueba instancia `SlowPracticeSessionController` y captura el callback BPM para confirmar la propagación de la transición.

## 5. Criterios de Rendimiento y Benchmarking

No modifica temporización de audio, callbacks de tiempo real ni recursos del sistema. Las pruebas son unitarias y deterministas.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Suite unitaria focal aprobada.
- [ ] Analyzer, formato y `git diff --check` limpios.
- [ ] LCOV y CI oficial del PR revisados antes de integrar.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/tuner/presentation/controllers/slow_practice_session_controller.dart`
2. `lib/features/pedagogy/domain/slow_practice_progression.dart`
3. `lib/features/practice_evaluator/domain/practice_report_entity.dart`
4. CI #1595, LCOV del PR #1057.
