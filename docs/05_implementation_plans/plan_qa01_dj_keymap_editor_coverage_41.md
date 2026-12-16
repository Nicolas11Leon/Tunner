# Plan QA-01: cobertura del editor de atajos DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-DJ-KEYMAP-2026-041`
- **Título de la Implementación:** Pruebas de captura y edición de atajos DJ
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-041](../03_technical_specifications/qa01_dj_keymap_editor_coverage_41.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Ampliar la cobertura de `dj_keymap_editor_modal.dart`, actualmente en 108/171 líneas según LCOV oficial del PR #1041, verificando captura de teclado, filtros y reset mediante la API pública.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Suite de widgets directa, especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios productivos, hardware, persistencia externa, FFI y dependencias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el proyecto; dependencias existentes.
- **Riesgo Tecnológico:** Sin dependencias nativas; los eventos son simulados por `WidgetTester`.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Confirmar baseline 108/171 y revisar la cobertura parcial existente.
- [x] Inspeccionar rutas de categoría, captura y reset.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir filtrado, eventos de tecla, cancelación, nueva vinculación y reset; suite focal 5/5 y regresión UI 8/8.
- [ ] Mantener el archivo de test bajo 700 LOC; no usar APIs privadas.

### Paso 3: Verificación y ciclo CI

- [ ] Suite focal/regresiones, analyzer, formato, tamaño y `git diff --check` limpios.
- [ ] Confirmar CI y secret scan verdes; corregir fallos CI reproducibles.
- [ ] Integrar en `qa` después de todos los gates verdes y registrar LCOV post-merge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` tras PR #1041, commit `da7e53186e449e299329c621eeb4013c031bb181`.
- **Mitigación Inmediata:** Retirar suite y documentos; sin cambios productivos.

## 5. Criterios de Aceptación

- [ ] Tests deterministas, sin hardware ni esperas activas.
- [ ] CI y secret scan del PR pasan todos los checks.
- [ ] LCOV oficial y tracker QA-01 actualizados; #810 permanece abierta hasta 90%.
