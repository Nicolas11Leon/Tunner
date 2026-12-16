# Plan QA-01: cobertura de menús del shell de escritorio

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-DESKTOP-MENUS-2026-043`
- **Título de la Implementación:** Pruebas de acciones y navegación de menús del shell
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-043](../03_technical_specifications/qa01_studio_desktop_menus_coverage_43.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar la cobertura de `StudioDesktopMenus`, actualmente 103/163 según LCOV oficial de PR #1043, probando selección de acciones y navegación visibles. Se corrige el overflow reproducible de la fila de versión en el diálogo About haciendo flexible la columna de texto.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Suite widget directa, ajuste visual localizado del diálogo About, especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios en servicios del sistema, dependencias nuevas, audio y comportamiento funcional de otros componentes.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el proyecto; dependencias existentes.
- **Riesgo Tecnológico:** No introduce FFI, plugins ni cargas de trabajo fuera del hilo UI de tests.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Auditoría

- [x] Confirmar LCOV 103/163 y buscar suites directas existentes.
- [x] Leer las plantillas canónicas y redactar especificación y plan antes de modificar código de prueba.

### Paso 2: Pruebas de comportamiento

- [x] Suite widget cubre callbacks de los cinco menús, toggles del controlador, navegación canónica y About; 5/5 pruebas pasan. LCOV focal aislado: `studio_desktop_menus.dart` 164/164 (100%).
- [x] El test reprodujo overflow horizontal; `Expanded` permite ajustar la columna al ancho disponible. `tester.takeException()` confirma que About no genera error de layout.
- [ ] Mantener el archivo de prueba bajo 700 LOC y sin APIs privadas.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 5/5, `flutter analyze` sin issues, formato Dart, archivo test 225 LOC (<700) y `git diff --check` limpios.
- [ ] Confirmar CI, secret scan y LCOV oficiales; integrar en `qa` con todos los gates verdes.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` tras PR #1043, commit `800ebe6f2234d63b307d4a6a3c2f48ad0ff7c9ef`.
- **Mitigación Inmediata:** Revertir el ajuste de layout; la suite y los documentos pueden retirarse independientemente.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Pruebas deterministas y sin servicios externos.
- [x] CI #1576 y secret scan #601 pasan todos los checks. DSP-05 macOS pasó al reintentar la comparación ruidosa; los otros checks no presentaron fallos.
- [x] LCOV oficial del PR: `studio_desktop_menus.dart` 164/164; combinado 74.316/82.887 (89,6594%), 283 líneas restantes. Tracker actualizado; #810 permanece abierta hasta 90%.
