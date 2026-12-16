# Plan QA-01: cobertura de la sesión pedagógica del afinador

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-TUNER-PEDAGOGY-2026-039`
- **Título de la Implementación:** Pruebas para `TunerPedagogySessionController`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-039](../03_technical_specifications/qa01_tuner_pedagogy_session_coverage_39.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar cobertura de `tuner_pedagogy_session_controller.dart`, que está en 150/205 líneas según CI #1564, validando operaciones pedagógicas existentes mediante la API pública.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Suite unitaria directa, especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios productivos, hardware, dependencias, persistencia externa y refactors de arquitectura.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el proyecto; dependencias existentes.
- **Riesgo Tecnológico:** Sin FFI ni plugins; operaciones aisladas en `TunerVmContext`.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Confirmar baseline 150/205 y ausencia de suite directa.
- [x] Revisar ramas de perfil, tareas, Auto-Tune, evaluación y Minus-One.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir perfiles, estados de tareas/lecciones, respuestas auditivas, carga/evaluación de tomas, Minus-One, conversión y ajuste de escala.
- [x] Suite nueva de 203 LOC; sin acceso a APIs privadas.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 9/9 y regresión Ebbinghaus 2/2; analyzer, formato y `git diff --check` limpios.
- [ ] Confirmar CI post-merge #1565: shards, análisis, builds e integración pasaron; build macOS sigue ejecutándose. Secret scan #590 pasó.
- [ ] Integrar en `qa` solo tras CI post-merge exitoso y registrar LCOV.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` después de PR #1039, commit `9a2ea753841109e0023397554e4d320e002a40c6`.
- **Mitigación Inmediata:** Retirar suite y documentos; no hay cambios de producción.

## 5. Criterios de Aceptación

- [ ] Tests deterministas que verifican los efectos y estados posteriores del controlador.
- [ ] CI y secret scan del PR pasan todos los checks.
- [ ] LCOV oficial pre/post-merge y tracker QA-01 actualizados; #810 queda abierta hasta 90%.
