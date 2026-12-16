# Especificación técnica: cobertura de atajos de navegación QA-01

## Metadatos del Documento
- **ID del Documento:** DOC-QA01-2026-05
- **Título Oficial:** Cobertura de acciones de atajos globales y DJ
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor Tunner

## 1. Resumen Ejecutivo
Esta tranche amplía las pruebas de comportamiento de `MainShellShortcuts`, cuyos atajos conectan intents de teclado con acciones del shell y del `TunerViewModel`. El objetivo es cubrir rutas aún sin ejecución en LCOV, sin alterar producción.

El artefacto `coverage-report` de CI #1518 midió este archivo en 72/157 líneas cubiertas (45,86%). La cobertura combinada de `lib/core/` y `lib/features/` fue 73.352/82.884 (88,4996%).

## 2. Contexto del Problema y Justificación Teórica
### 2.1 Planteamiento del Problema
Las pruebas existentes verifican parte del mapa de atajos y algunas acciones, pero dejan rutas de transporte, grabación, foco de secciones y protección de campos de texto sin validar mediante `Actions`.
### 2.2 Fundamento Teórico / Físico / Musical
No aplica: esta iteración valida despacho de intents y estado de UI; no introduce procesamiento de audio ni cálculos musicales.

## 3. Especificación Funcional Detallada
### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Cada acción global cubierta produce el cambio observable esperado en el modelo o shell.
- **REQ-02:** Las acciones protegidas quedan deshabilitadas mientras un campo de texto tiene foco.
- **REQ-03:** Las pruebas ejercitan rutas públicas y no modifican producción.
### 3.2 Casos de Borde y Condiciones de Error
- La ruta de silencio de pánico tolera metrónomo y grabación inactivos.
- La grabación se inicia o detiene según el estado del modelo.
- El foco de un `TextField` bloquea una acción protegida y permite la acción tras perder el foco.

## 4. Diseño Técnico y Arquitectura de la Solución
### 4.1 Capa de Dominio (Domain Layer)
No se modifica; las pruebas observan operaciones existentes en `TunerViewModel`.
### 4.2 Capa de Infraestructura / Datos (Data Layer)
No se modifica; un servicio de metrónomo de prueba cuenta operaciones sin hardware.
### 4.3 Capa de Presentación (Presentation Layer)
Las pruebas registran `Action<Intent>` en Flutter `Actions` y validan efectos sobre `MainShellContext` y `TunerViewModel`.

## 5. Criterios de Rendimiento y Benchmarking
No se añaden ciclos, timers ni trabajo de audio. Pruebas deterministas headless; benchmark no aplicable.

## 6. Plan de Pruebas y Validación (QA)
- [x] Suite focal: 3 tests pasan; prueba todas las guardas asociadas a intents globales/DJ y despacho de navegación.
- [x] `flutter analyze --no-pub` sin incidencias; `git diff --check` limpio.
- [x] LCOV focal sube de 72/157 a 97/157 (+25 líneas); el porcentaje combinado queda pendiente del CI consolidado.

## 7. Referencias Técnicas y Bibliografía
1. Flutter `Actions` e `Intent` API utilizada por los atajos.
2. `docs/05_implementation_plans/PLAN_QA_01_coverage_90_percent.md`.
