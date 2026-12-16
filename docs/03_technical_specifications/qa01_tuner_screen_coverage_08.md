# Especificación técnica: cobertura de acciones de TunerScreen

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-08`
- **Título Oficial:** Cobertura de integración de acciones y rutas de TunerScreen
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor Tunner

## 1. Resumen Ejecutivo

La pantalla principal del afinador contiene acciones para abrir herramientas musicales, controlar el modo, cambiar de workspace y presentar estados condicionales de sesión. Esta tranche añade cobertura de widget sobre las interacciones públicas que aún no quedan ejercitadas por la suite existente, usando los componentes reales y el `TunerViewModel`.

La cobertura busca reducir el déficit de la issue #810 con verificaciones observables, sin añadir lógica ni dependencias de producción. El LCOV de CI #1525 identifica 91 líneas no ejecutadas en `tuner_screen.dart`; la cobertura que se obtenga localmente se contrastará con el artefacto consolidado de CI.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las pruebas actuales ejercitan cambios de modo y workspace, pero no cubren uniformemente las acciones que abren modales, el menú de herramientas DSP y los callbacks de composición/producción. Se requiere comprobar que los controles visibles producen la navegación esperada y que las vistas condicionales permanecen coherentes.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: la tranche verifica interacción y composición de widgets; no modifica algoritmos acústicos ni cálculos musicales.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cada acción probada debe abrir su modal o modificar el estado observable del `TunerViewModel`.
- **REQ-02:** Las acciones de biblioteca y mezcla invocadas desde los workspaces deben conservar su contexto y abrir el componente correspondiente.
- **REQ-03:** El menú DSP debe despachar las opciones accesibles a sus herramientas asociadas.
- **REQ-04:** Los controles condicionales del reporte y la grabación solo deben estar presentes cuando existe el estado de sesión correspondiente.
- **REQ-05:** La cabecera de calibración debe adaptarse al ancho del bottom sheet sin overflow horizontal.

### 3.2 Casos de Borde y Condiciones de Error

- Verificar apertura y cierre de modales sin excepciones de layout; el caso de calibración había reproducido un overflow de 18 px en su cabecera.
- Evitar aserciones sobre miembros privados o detalles de implementación.
- No simular dispositivos de audio ni hacer depender el resultado de hardware.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. Se utiliza el estado público de `TunerViewModel` para comprobar las transiciones visibles.

### 4.2 Capa de Infraestructura / Datos

Sin cambios. Los servicios de audio de prueba son fakes sin acceso a dispositivos.

### 4.3 Capa de Presentación

Una suite de widget independiente monta `TunerScreen` con `ChangeNotifierProvider`, interactúa con claves/etiquetas visibles, abre las herramientas y valida el comportamiento público.

## 5. Criterios de Rendimiento y Benchmarking

No se ejecutan benchmarks: no hay cambios de producción ni de procesamiento de audio.

## 6. Plan de Pruebas y Validación (QA)

- [x] Prueba focal de widget aprobada (4/4) y regresiones relacionadas aprobadas (14/14).
- [x] `flutter analyze --no-pub` sin incidencias.
- [x] `dart format` aplicado y `git diff --check` limpio.
- [x] La ruta de calibración ya no presenta el overflow horizontal reproducido en el test.
- [x] PR #1026 a `qa`; CI #1527 y secret scan #551 pasaron todos los checks.
- [x] LCOV consolidado CI #1527: `core/` + `features/` = 73.536/82.886 (88,7194%); `tuner_screen.dart` 532/573 (+50). #810 sigue abierta; faltan 1.062 líneas.

## 7. Referencias Técnicas y Bibliografía

1. [Issue #810: cobertura LCOV combinada de `lib/core/` y `lib/features/`](https://github.com/Nicolas11Leon/Tunner/issues/810).
2. [Plan maestro de cobertura QA-01](../../05_implementation_plans/PLAN_QA_01_coverage_90_percent.md).
