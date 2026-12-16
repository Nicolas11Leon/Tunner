# Plan de implementación: Cobertura QA-01 de `TunerVmActionsMixin`

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-TUNER-2026-034`
- **Título de la Implementación:** Cubrir acciones públicas delegadas del afinador
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no cambia arquitectura ni contratos
- **Documento Funcional Base:** [Especificación QA-01 de TunerVmActionsMixin](../03_technical_specifications/qa01_tuner_actions_mixin_coverage_34.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Incrementar la cobertura real de `tuner_vm_actions_mixin.dart` mediante invocaciones de su API pública con aserciones de estado y resultado.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Nuevos tests focales, fakes mínimos y documentación QA-01.
- **Excluido (Out-of-Scope):** Cambios a producción, contratos, dependencias, exclusiones LCOV o gate de cobertura.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el repositorio; no se añaden dependencias.
- **Riesgo Tecnológico:** Sin FFI o código de audio de producción nuevo. Los servicios falsos conservan el comportamiento determinista.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio

- [x] Reutilizar entidades y contratos existentes; no se requieren cambios de dominio.

### Paso 2: Capa de Infraestructura / Datos

- [x] Usar fakes para los servicios que podrían acceder a hardware o persistencia.

### Paso 3: Capa de Presentación

- [x] Cubrir calibración/entrada, análisis de timbre, SoundFont, motivación de práctica y seguridad de monitorización con aserciones observables.
- [x] Suite focal 5/5; el archivo de test mide 158 LOC (<700) y cubre 30/70 líneas anteriormente no ejecutadas del mixin.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Ejecutar suite focal, análisis estático, formato y `git diff --check`.
- [x] CI #1550 reporta 344/384 en el mixin y 73.914/82.886 combinado; todos los checks salvo el build macOS de release están verdes.
- [ ] Esperar resultado macOS, integrar y registrar el LCOV post-merge.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `8bb370c7e9cab2c8f1bd7aa13ca8ca960306cc1e` (qa antes de esta tranche).
- **Mitigación Inmediata:** Revertir exclusivamente los cambios de tests y documentación; no se modifica producción.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Los nuevos casos y las suites afectadas pasan.
- [ ] Análisis, formato, diff y límites de archivo pasan.
- [ ] CI y secret scan están verdes antes de integrar.
- [ ] La documentación y el issue #810 registran la métrica oficial; QA-01 permanece abierto hasta llegar a 90% combinado.
