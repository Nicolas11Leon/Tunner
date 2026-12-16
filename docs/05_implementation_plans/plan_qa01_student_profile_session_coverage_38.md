# Plan QA-01: cobertura de `StudentProfileSession`

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-STUDENT-PROFILE-2026-038`
- **Título de la Implementación:** Pruebas de comportamiento para la sesión de perfiles de estudiante
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-038](../03_technical_specifications/qa01_student_profile_session_coverage_38.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura verificable de `student_profile_session.dart`, actualmente 35/94 líneas en el LCOV post-merge #1562. La suite cubrirá transiciones y errores del estado pedagógico sin tocar producción ni dependencias.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Suite directa, especificación técnica, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios en almacenamiento productivo, UI, modelo de datos y reglas pedagógicas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK Flutter/Dart fijado por el proyecto; dependencias existentes.
- **Riesgo Tecnológico:** Sin FFI, plugins, red ni hardware. No se afecta el bucle de UI ni el audio.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Confirmar baseline oficial 35/94 y ausencia de suite directa.
- [x] Inspeccionar el contrato del store, los modelos de progreso y el contexto de tuner.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir carga por defecto/existente, restauración, persistencia, selección y creación.
- [x] Cubrir validaciones, capacidad máxima y fallos de lectura/guardado.
- [ ] Mantener la suite debajo de 700 LOC y evitar probar miembros privados.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 13/13 (94/94 líneas local); regresión de diálogo 2/2; analyzer, formato, `git diff --check` y límite LOC limpios.
- [x] CI #1563 y secret scan #588 verdes; LCOV oficial `student_profile_session.dart` 94/94 (+59) y combinado 74.066/82.886 (+61 netas, 89,3589%); 532 líneas pendientes.
- [ ] Integrar en `qa` solo con checks verdes y registrar el delta post-merge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` después de PR #1038, commit `4aa0da42492cb8f59665e72ef087bf9dfb557598`.
- **Mitigación Inmediata:** Retirar la suite y sus documentos; no hay cambios de producción.

## 5. Criterios de Aceptación

- [ ] Las pruebas verifican cambios de estado y errores observables; archivo menor de 700 LOC.
- [ ] CI y secret scan del PR pasan sin checks fallidos.
- [ ] El tracker registra LCOV oficial pre-merge y post-merge; #810 sigue abierto mientras falte el 90%.
