# Plan QA-01: cobertura del árbol de navegación

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-NAVIGATION-TREE-2026-044`
- **Título de la Implementación:** Pruebas de organización y navegación del árbol principal
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-044](../03_technical_specifications/qa01_main_shell_navigation_tree_coverage_44.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de `MainShellNavigationTree`, con baseline LCOV de PR #1044 de 175/239 líneas (73,22%), verificando rutas de drop por defecto y selección/navegación observable.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Suite focal de comportamiento, ajuste del viewport DND y del path provider de test para aislar su persistencia, actualización de esta especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios de producción salvo defecto reproducible, cambios a contratos del filesystem/drag and drop, dependencias nuevas, DSP y rediseño UI.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK Flutter/Dart fijado por el repositorio; dependencias existentes.
- **Riesgo Tecnológico:** No introduce FFI, plugins ni paquetes. Las pruebas usan repositorio de memoria y no alteran el rendimiento de producción.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Auditoría

- [x] Leer plantillas canónicas y preparar esta especificación y plan antes de cambiar código.
- [x] Revisar LCOV de CI #1576 y suite directa existente; confirmar rutas de drop predeterminado aún no cubiertas.

### Paso 2: Pruebas de comportamiento

- [ ] Verificar drop unitario y batch por el callback predeterminado, no-op y datos inexistentes.
- [ ] Corregir en la suite DND existente la interacción con el archivo fuera del viewport ampliando el viewport widget de forma explícita.
- [ ] Cubrir acciones observables de selección/navegación sin invocar hardware ni modales externos.
- [ ] Mantener cada suite bajo 700 LOC y reutilizar fixtures deterministas.

### Paso 3: Verificación y ciclo CI

- [x] Suite nueva 4/4 y regresión DND 4/4.
- [x] `flutter analyze` limpio; formato y diff limpios; archivos de prueba 240 y 379 LOC.
- [ ] CI, secret scan y LCOV oficiales verdes; merge secuencial en `qa` y verificación posmerge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` en `231ff1baa38d7f0c830672c45855326696433a5b`.
- **Mitigación Inmediata:** Revertir el commit de pruebas/documentación sin cambiar contratos ni estado persistido.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Casos deterministas prueban el efecto real del filesystem en memoria y las acciones públicas del árbol.
- [ ] Suites/analyzer/controles de LOC limpios y cada archivo menor de 700 LOC.
- [ ] LCOV oficial y tracker QA-01 actualizados; #810 sigue abierta hasta verificar el 90% posmerge.
