# Plan de implementación: cobertura de atajos de navegación QA-01

## Metadatos del Plan
- **ID del Plan:** PLAN-QA01-NAVIGATION-2026-05
- **Título de la Implementación:** Pruebas de acciones de atajos globales y DJ
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se modifica arquitectura ni dependencias
- **Documento Funcional Base:** [Especificación de atajos](../03_technical_specifications/qa01_navigation_shortcuts_coverage_05.md)

## 1. Alcance y Objetivos de la Implementación
### 1.1 Objetivo Primario
Cubrir rutas de despacho aún no ejercitadas en `MainShellShortcuts` mediante pruebas focales de UI, manteniendo la conducta actual y aportando líneas al objetivo de 90% de #810.
### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** pruebas de `Actions`, guardas de foco, transporte, grabación, navegación y estado de terminal.
- **Excluido:** cambios de producción, nuevos atajos, dependencias, casos de uso, ADR o benchmark.

## 2. Análisis de Dependencias y Tecnologías
- **Versiones de Librerías / SDKs:** versiones Flutter/Dart del lockfile; no se añaden paquetes.
- **Riesgo Tecnológico:** no introduce FFI ni dependencias nativas; no afecta al loop de audio ni al rendimiento en ejecución.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)
### Paso 1: Inspección del gap
- [x] Medir cobertura por archivo desde LCOV de CI #1518.
- [x] Revisar la suite existente y limitar el alcance a rutas observables.
### Paso 2: Pruebas de presentación
- [x] Añadir prueba de guardas para todos los intents protegidos en mapas global/DJ y despacho de rutas observables.
- [x] Sin cambios de producción ni duplicación de aserciones existentes.
### Paso 3: Pruebas, verificación y limpieza
- [x] Suite focal: 3 tests aprobados; `flutter analyze --no-pub` sin incidencias.
- [x] Formato y `git diff --check` limpios; el único archivo nuevo de prueba tiene menos de 100 LOC.
- [ ] Medir LCOV consolidado al completarse CI y registrar la siguiente tranche.

## 4. Estrategia de Rollback (Plan de Contingencia)
- **Punto de Restauración Git:** `72eefda0748fdaf4d891a251100c66192271052c` (qa, PR #1022).
- **Mitigación Inmediata:** revertir únicamente el commit de pruebas/documentación si la suite revela una regresión.

## 5. Criterios de Aceptación (Definition of Done)
- [ ] Código adherido a `AGENTS.md`.
- [ ] Sin cambios de producción ni busy-wait.
- [ ] Suite focal aprobada y analyzer limpio.
- [ ] Documentación actualizada con LCOV y CI.
- [ ] Integrar en `qa` solo tras CI verde; #810 sigue abierto hasta llegar al 90% combinado.
