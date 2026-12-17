# Plan QA-01: interacciones del modal Vocal AutoTune (paso 45)

- **ID del Plan:** PLAN-GLOBAL-QA01-VOCAL-AUTOTUNE-2026-045
- **Título de la Implementación:** Completar cobertura de interacciones del modal Vocal AutoTune
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no hay decisión arquitectónica nueva
- **Documento Funcional Base:** [Especificación del paso 45](../03_technical_specifications/qa01_vocal_autotune_modal_coverage_45.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Agregar pruebas de widget sobre ramas de preset, escala y controles DSP de la interfaz, reduciendo las 69 líneas ejecutables no cubiertas que identificó el baseline oficial de `vocal_autotune_modal.dart`.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Extender `test/features/vocal_autotune/vocal_autotune_ui_test.dart` con interacciones faltantes y verificaciones de estado.
  - Actualizar el registro QA-01 con resultados de CI y cobertura oficial.
- **Excluido (Out-of-Scope):**
  - Modificar producción, DSP, dependencias, contratos o el cálculo LCOV.
  - Afirmar que QA-01 está completo antes de alcanzar 90% combinado.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Se conserva Flutter estable fijado por CI y las dependencias existentes.
- **Riesgo Tecnológico:** No introduce FFI ni afecta el hilo de audio. Riesgo bajo, limitado al layout e interacción widget.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
- [x] Reusar entidades y contratos existentes sin cambios.

### Paso 2: Capa de Infraestructura / Datos
- [x] Reusar los fakes de servicios existentes sin cambios.

### Paso 3: Capa de Presentación
- [x] Añadir cobertura para presets Natural/Pop y selección de escala.
- [x] Añadir cobertura para sliders de retune, corrección y mezcla.
- [x] Añadir cobertura del cierre del modal.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Ejecutar suite widget focal (15/15), análisis estático (sin issues), formato y `git diff --check`.
- [ ] Revisar LCOV oficial y el CI completo de PR; corregir fallos antes del merge.
- [x] Actualizar tracker QA-01 con baseline oficial posmerge #1591 y delta local; completar el resultado oficial tras PR.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `416cc97db82f31b333822afdb4c386b62c592abe` (qa, merge de PR #1055).
- **Mitigación Inmediata:** Revertir el commit de pruebas y documentación de esta tranche si la suite existente se vuelve inestable.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cambios y pruebas conformes a `AGENTS.md`.
- [ ] Suite focal y análisis estático pasan.
- [ ] Documentación y tracker registran los resultados observados.
- [ ] CI y secret scan pasan; PR integrada por squash a `qa`.
