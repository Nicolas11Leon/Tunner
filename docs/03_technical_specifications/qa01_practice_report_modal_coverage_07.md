# Especificación técnica: cobertura del reporte de práctica

## Metadatos del Documento
- **ID del Documento:** DOC-QA01-2026-07
- **Título Oficial:** Rutas visuales y actualización del reporte de práctica
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor Tunner

## 1. Resumen Ejecutivo

Esta tranche amplía las pruebas de presentación de `PracticeReportModal`. El LCOV de CI #1522 mide 278/367 líneas cubiertas (75,75%). Se priorizan el cambio del reporte recibido por widget, los grados de desempeño, el layout estrecho y la tarjeta condicional de una toma grabada.

La cobertura combinada de `lib/core/` y `lib/features/` está en 73.422/82.884 (88,584%); faltan 1.174 líneas cubiertas para el 90% al denominador actual.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las suites existentes cubren el informe con notas críticas y el drop de tomas de audio, pero dejan estados visibles de actualización, grades alternos, ancho reducido y grabación asociada sin ejercerlos juntos.

### 2.2 Fundamento Teórico / Físico / Musical

No se agregan fórmulas ni tratamiento de audio. El tiempo y duración mostrados proceden de `PracticeRecordingEntity`; las pruebas validan su presentación.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Una actualización del reporte actualiza título y grado renderizados.
- **REQ-02:** Los cinco grades visibles conservan su letra y camino de presentación.
- **REQ-03:** El reporte se distribuye en dos filas cuando el ancho disponible es menor a 460 px.
- **REQ-04:** Una sesión con grabación muestra su duración y control de escucha.

### 3.2 Casos de Borde y Condiciones de Error
- Un reporte nuevo con listas vacías conserva un layout válido.
- Cambios sucesivos de grade no dejan datos del widget anterior.
- El ancho móvil mantiene visibles los cuatro indicadores sin overflow.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
No se modifica; se construyen entidades de reporte y grabación existentes.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
No se modifica ni se inicia reproducción de audio.

### 4.3 Capa de Presentación (Presentation Layer)
Una prueba de widget actualiza `PracticeReportModal` con la misma key y verifica layout estrecho, grades y tarjeta de toma grabada mediante texto y claves visibles.

## 5. Criterios de Rendimiento y Benchmarking

No se altera renderizado ni audio en producción; benchmark no aplicable.

## 6. Plan de Pruebas y Validación (QA)
- [x] Suite focal: 4 tests aprobados para actualización, los cinco grades, layout estrecho y grabación.
- [x] `flutter analyze --no-pub`, formato y `git diff --check` limpios.
- [x] Unión por línea con CI #1522: `practice_report_modal.dart` sube de 278/367 a 314/367 (+36); cobertura combinada queda pendiente del CI completo.

## 7. Referencias Técnicas y Bibliografía
1. `lib/features/practice_evaluator/presentation/practice_report_modal.dart`.
2. `docs/05_implementation_plans/PLAN_QA_01_coverage_90_percent.md`.
