# Plan QA-01: cobertura del handler de drag-and-drop de partituras

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-SCORE-DND-2026-037`
- **Título de la Implementación:** Pruebas de comportamiento para `TunerScoreDragDropHandler`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-037](../03_technical_specifications/qa01_tuner_score_drag_drop_coverage_37.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar cobertura de rutas observables en el handler de drag-and-drop mediante una suite directa inferior a 700 LOC. Baseline del CI post-merge #1037 (#1560): `tuner_score_drag_drop_handler.dart` 74/142 y cobertura combinada `core/` + `features/` de 73.960/82.886 (89,2310%). CI #1560 y secret scan #585 finalizaron en verde.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Suite focal, especificación, plan y actualización de seguimiento QA-01.
- **Excluido (Out-of-Scope):** Cambios de arquitectura, dependencias, persistencia real y cambios de producción salvo defecto reproducible.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el proyecto; solo dependencias existentes.
- **Riesgo Tecnológico:** No usa FFI, canales ni disco real. Tests deterministas de lógica de coordinación.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Confirmar 68 líneas pendientes en CI #1558 y ausencia de suite dedicada.
- [x] Mapear ramas públicas de anexado, bytes, lookup de paquetes, importación y transcripción.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir anexado de compases, prioridad y fallos de resolución de bytes, lookup de paquetes.
- [x] Cubrir apertura/anexado de notación y transcripción con estados de error.
- [ ] Evitar duplicar suites de integración existentes y no probar miembros privados.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 14/14, cobertura local 118/142; análisis `flutter analyze --no-pub --no-fatal-infos`, formato, `git diff --check` y límite de 700 LOC limpios.
- [ ] CI, secret scan y LCOV oficial verdes; investigar todo fallo reproducible.
- [ ] Integrar en `qa`, verificar CI post-merge y actualizar déficit contra el 90%.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` tras squash de PR #1037, commit `1dfa909ef29f795cc6764dfc743da2a09e068465`.
- **Mitigación Inmediata:** Retirar suite y referencias documentales; no se prevé tocar producción.

## 5. Criterios de Aceptación

- [ ] Tests de comportamiento pasan de forma determinista y el archivo es menor a 700 LOC.
- [ ] CI y secret scan pre-merge pasan completamente; todo fallo transitorio queda diagnosticado/reintentado.
- [ ] LCOV post-merge documenta el delta y el total combinado; #810 solo se cierra al alcanzar 90%.
