# Especificación técnica: Cobertura QA-01 de `TunerVmActionsMixin`

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-034`
- **Título Oficial:** Cobertura de acciones públicas del `TunerViewModel`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor Tunner

## 1. Resumen Ejecutivo

Este documento define pruebas de comportamiento para los métodos públicos de `TunerViewModel` delegados por `TunerVmActionsMixin`. El reporte QA-01 mantiene este mixin entre los archivos con más líneas ejecutables pendientes; varias acciones no tienen invocación directa en las suites actuales.

El lote cubrirá grupos de acciones accesibles con servicios deterministas y comprobará cambios de estado públicos, resultados y errores de configuración. No se cambiará producción ni se alterará el contrato de las acciones.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La cobertura de métodos de fachada puede quedar incompleta aunque cada controlador delegado tenga pruebas propias. Esto deja sin verificar el encaminamiento entre la API pública del view model y sus controladores. El archivo objetivo tiene 70 líneas no cubiertas sobre 384 en el LCOV previo a #1033; la cifra post-merge #1033 se registrará desde su artefacto.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica una fórmula física específica: las pruebas verifican despacho de acciones. Los casos de audio conservarán los parámetros musicales y temporales definidos por sus contratos existentes.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cada caso debe invocar métodos públicos del `TunerViewModel` y verificar un resultado visible u observable, no solo ejecutar una llamada sin aserción.
- **REQ-02:** Cubrir calibración de micrófono y selección de entrada, análisis de timbre sin muestras, preset de SoundFont, objetivo semanal de práctica y evaluación de endpoints de monitoreo, siempre con resultados públicos observables.
- **REQ-03:** Mantener los archivos de prueba bajo 700 líneas y no cambiar producción para perseguir cobertura.

### 3.2 Casos de Borde y Condiciones de Error

- Métodos con dependencias opcionales no configuradas deben mantener y verificar sus errores de contrato.
- Entradas fuera de rango o duplicadas se validan solamente si el controlador expone el resultado por API pública.
- Las operaciones asíncronas se esperan explícitamente; no se usan esperas activas.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. Se usan entidades actuales de afinación, workspace, práctica y endpoints.

### 4.2 Capa de Infraestructura / Datos

Los tests inyectan servicios falsos ya usados por la suite de `TunerViewModel`. No se accede a micrófono, archivos, red o hardware real.

### 4.3 Capa de Presentación

Las aserciones usan getters y resultados públicos del `TunerViewModel`; no dependen de detalles privados de los controladores.

## 5. Criterios de Rendimiento y Benchmarking

No hay cambios productivos ni trabajo nuevo en el hilo de UI. El lote debe ejecutarse con tests Dart/Flutter deterministas y sin temporizadores reales prolongados.

## 6. Plan de Pruebas y Validación (QA)

- [x] Seleccionar acciones de calibración, timbre/SoundFont, motivación y seguridad de monitoreo en un test de 158 líneas.
- [x] Suite focal 5/5; `flutter analyze --no-pub --no-fatal-infos` limpio; formato y `git diff --check` correctos.
- [x] Comparación por línea del test focal contra LCOV #1548: cubre 30 de las 70 líneas previamente no ejecutadas del mixin.
- [x] CI #1550 cubre `tuner_vm_actions_mixin.dart` en 344/384 líneas (+30 vs. base #1549); cobertura combinada 73.914/82.886 (89,1755%), +91 líneas netas.
- [x] Tests, análisis, builds Android/Linux/Windows, MCP AOT, integración Linux, shards y benchmarks pasaron; el build macOS de release aún está ejecutándose.
- [ ] Completar el build macOS y verificar LCOV post-merge tras integrar.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/tuner/presentation/controllers/tuner_vm_actions_mixin.dart`
2. `docs/03_technical_specifications/qa01_lcov_core_features_coverage.md`
3. `docs/05_implementation_plans/PLAN_QA_01_coverage_90_percent.md`
