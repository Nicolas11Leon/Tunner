# Plan QA-01: controlador de práctica lenta (paso 47)

- **ID del Plan:** PLAN-GLOBAL-QA01-SLOW-PRACTICE-2026-047
- **Título de la Implementación:** Cubrir validación de pasadas y progresión de BPM
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no hay decisión arquitectónica nueva
- **Documento Funcional Base:** [Especificación del paso 47](../03_technical_specifications/qa01_slow_practice_session_controller_coverage_47.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar cobertura de `slow_practice_session_controller.dart` desde 0/23 mediante pruebas directas para pasadas limpias, fallidas y estructuras musicales incompletas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Añadir suite unitaria del controlador de práctica lenta y el callback BPM.
  - Actualizar tracker QA-01 con CI y cobertura oficial.
- **Excluido (Out-of-Scope):**
  - Modificar controlador, evaluación de notas o progresión productiva.
  - Cambiar temporización del metrónomo o comportamiento DSP.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Solo Flutter/Dart estables fijados por CI y las entidades existentes.
- **Riesgo Tecnológico:** No introduce dependencias, FFI o trabajo en el hilo de audio.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
- [x] Reusar entidades de reporte y progresión sin cambios.

### Paso 2: Capa de Infraestructura / Datos
- [x] Usar contexto aislado; sin hardware ni servicios externos.

### Paso 3: Capa de Presentación
- [x] Verificar que el cambio de etapa se propague al callback de BPM.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Suite focal 2/2; controlador en 23/23 líneas en LCOV aislado; analyzer sin issues, formato y `git diff --check` limpios. Archivo de prueba: 108 LOC.
- [ ] Revisar CI y LCOV oficial; corregir fallos antes de merge.
- [ ] Actualizar el tracker con resultado oficial y mantener QA-01 abierto hasta 90%.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `1c7a45f3916dfdea8db45966d25c97f5d0a1cd2a` (merge de PR #1057).
- **Mitigación Inmediata:** Revertir el test y documentación si afectan negativamente al tiempo o estabilidad de suite.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cambios conformes a `AGENTS.md`.
- [ ] Pruebas unitarias focales y análisis estático pasan.
- [ ] Documentación y tracker registran evidencia.
- [ ] CI y secret scan pasan; PR integrada por squash en `qa`.
