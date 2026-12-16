# Plan QA-01: cobertura del controlador de composición

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-COMPOSITION-WORKSPACE-2026-042`
- **Título de la Implementación:** Pruebas de bucle y edición del lienzo de composición
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-042](../03_technical_specifications/qa01_composition_workspace_controller_coverage_42.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Ampliar la cobertura de `CompositionWorkspaceController`, actualmente 70/130 según el LCOV oficial post-merge #1572, validando el bucle A-B y las interacciones de edición del lienzo.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Suite directa del controlador, especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios productivos, sonido real, rendering de producción y nuevas dependencias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el proyecto; solo dependencias ya existentes.
- **Riesgo Tecnológico:** Sin dependencias nativas nuevas; el pool de voces se limita a estado de prueba.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Auditoría

- [x] Confirmar LCOV 70/130 y auditar la suite directa existente.
- [x] Leer las plantillas canónicas y redactar la especificación y el plan antes de modificar pruebas.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir transiciones A-B, canvas write/select/erase y arrastre con assertions sobre los argumentos del ViewModel; suite 5/5.
- [x] Mantener el archivo de prueba bajo 700 LOC (273) y sin APIs privadas.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 5/5, regresiones 4/4, analyzer sin issues, formato y `git diff --check` limpios.
- [ ] Confirmar CI, secret scan y LCOV oficiales; integrar en `qa` al pasar todos los gates.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` tras PR #1042, commit `b531afb54cfb0979a79a38230dff622543705682`.
- **Mitigación Inmediata:** Retirar exclusivamente la suite y documentación añadidas.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Pruebas deterministas sin hardware ni esperas activas.
- [ ] CI y secret scan del PR pasan todos los checks.
- [ ] LCOV oficial y tracker QA-01 actualizados; #810 permanece abierta hasta 90%.
