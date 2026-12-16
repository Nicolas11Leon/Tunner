# Plan de implementación: cobertura del reporte de práctica

## Metadatos del Plan
- **ID del Plan:** PLAN-QA01-PRACTICE-REPORT-2026-07
- **Título de la Implementación:** Pruebas de widget del reporte de práctica
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se modifica arquitectura ni dependencias
- **Documento Funcional Base:** [Especificación del reporte](../03_technical_specifications/qa01_practice_report_modal_coverage_07.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Cubrir estados existentes de `PracticeReportModal` que faltan en LCOV y aumentar cobertura de #810 con pruebas observables.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** actualización del widget, variantes de grade, ancho móvil y presentación de grabación.
- **Excluido:** cambios de producción, reproducción de audio, algoritmos, dependencias, casos de uso y ADR.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart del lockfile; no se añaden paquetes.
- **Riesgo Tecnológico:** solo tests de widget headless; no accede a plugins ni al hardware de audio.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Inspección del gap
- [x] CI #1522 mide `practice_report_modal.dart` en 278/367 (75,75%).
- [x] Revisar las pruebas existentes de drops y notas críticas para cubrir solo caminos pendientes.

### Paso 2: Pruebas de presentación
- [ ] Añadir prueba observable para `didUpdateWidget`, grades, ancho estrecho y grabación.
- [ ] No modificar producción ni iniciar reproducción.

### Paso 3: Pruebas, verificación y limpieza
- [x] Suite focal: 4 tests aprobados; `flutter analyze --no-pub` limpio.
- [x] Formato y `git diff --check` limpios; la suite nueva tiene menos de 100 LOC.
- [x] Unión por línea con CI #1522: 278/367 → 314/367 (+36); actualizar cobertura global tras el CI completo.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `da0c2d2cdf82b92c6732fa0593b445708831b6b5` (qa, PR #1024).
- **Mitigación Inmediata:** revertir únicamente tests/documentación si la suite detecta una regresión visual.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido a `AGENTS.md`.
- [ ] Sin cambios de producción ni busy-wait.
- [ ] Suite focal y analyzer aprobados.
- [ ] Documentación actualizada con LCOV y CI.
- [ ] Integrar a `qa` solo con CI verde; #810 continúa abierto hasta el 90% combinado.
