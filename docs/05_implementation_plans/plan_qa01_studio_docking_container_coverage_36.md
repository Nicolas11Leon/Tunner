# Plan QA-01: cobertura del contenedor de acoplamiento del espacio de trabajo

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-DOCKING-2026-036`
- **Título de la Implementación:** Pruebas de comportamiento para `StudioWorkspaceDockingContainer`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-036](../03_technical_specifications/qa01_studio_docking_container_coverage_36.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Cubrir las rutas UI observables pendientes del contenedor de acoplamiento para elevar el LCOV combinado `lib/core/` + `lib/features/`. La referencia inicial oficial es CI #1554: 304/372 líneas cubiertas en `studio_workspace_docking_container.dart`; se confirmará la línea base post-merge de #1035 al terminar su CI.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Una suite widget focal, esta especificación, este plan y la actualización del seguimiento global QA-01.
- **Excluido (Out-of-Scope):** Cambios de producción salvo defecto reproducible, refactor arquitectónico, nuevas dependencias y cambios al modelo de layout.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK Flutter/Dart fijado por el proyecto; se reutilizan dependencias existentes.
- **Riesgo Tecnológico:** No introduce FFI, canales de plataforma ni dependencias. Afecta solo pruebas widget del isolate de UI.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Leer baseline LCOV y suites existentes.
- [x] Mapear gaps a controles/caminos públicos antes de escribir pruebas.

### Paso 2: Pruebas de presentación

- [x] Cubrir presets, preservación de panel faltante y reinicio.
- [x] Cubrir maximización/restauración y redimensionamiento de panel flotante con gestos deterministas.
- [x] Añadir únicamente casos que validen efectos observables y evitar duplicar los tests existentes de drag/drop.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 5/5 y suites de docking relacionadas 8/8 aprobadas.
- [x] Análisis, formato y `git diff --check` limpios; test 180 LOC.
- [x] CI #1558 y secret scan #583 completaron todos los jobs en verde. LCOV oficial: `studio_workspace_docking_container.dart` 311/372 (+7); combinado `core/` + `features/` 73.960/82.886 (+5), 89,2310%; restan 638 líneas para 90%.
- [ ] Integrar en `qa`, verificar CI post-merge y registrar LCOV; mantener #810 abierta mientras la cobertura sea menor al 90%.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` en el commit integrado de PR #1035 `67914b9dce40a515a3f3951fb58ba905a5abe70`.
- **Mitigación Inmediata:** Retirar la suite focal y sus referencias documentales; no se planean cambios de producción.

## 5. Criterios de Aceptación

- [ ] Suite focal y regresiones relacionadas terminan sin fallos.
- [ ] Todos los archivos nuevos permanecen debajo de 700 LOC.
- [ ] CI/secret scan y CI post-merge completan en verde.
- [ ] LCOV consolidado y déficit hacia 90% quedan documentados con números del artefacto oficial.
