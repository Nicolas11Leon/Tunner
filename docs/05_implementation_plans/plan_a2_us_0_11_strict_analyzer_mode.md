# Plan de Implementacion — A2-US-0.11: Analizador en Modo Strict (DEP-02)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P0-DEP-2026-011`
- **Titulo de la Implementacion:** `Activacion del modo strict del analizador Dart y remediacion integral en lib/, test/, bin/, scripts/ e integration_test/`
- **Fase del Proyecto:** `Fase P0 (Red de Seguridad - Auditoria v2 / Issue #309)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0213](../04_adrs/0213_strict_dart_analyzer_mode_and_static_safety.md)
- **Documento Funcional Base:** [Especificacion de Modo Strict](../03_technical_specifications/strict_analyzer_mode_specification.md) y [PLAN-GLOBAL-AUDIT2-2026-001](plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Activar las comprobaciones estrictas del analizador Dart (`strict-casts`, `strict-inference`, `strict-raw-types`) y las reglas de linter `discarded_futures` y `avoid_dynamic_calls` en `analysis_options.yaml`, y remediar sistematicamente todos los hallazgos resultantes en el repositorio hasta lograr `flutter analyze` con cero issues (`No issues found!`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Prueba contractual Test-First en `test/core/architecture/a2_us_0_11_strict_analyzer_options_test.dart`.
  - Actualizacion de `analysis_options.yaml`.
  - Correccion idiomatica de hallazgos en `lib/`, `bin/`, `scripts/`, `integration_test/` y `test/`.
  - Revision de bloques `catch (_)` innecesarios en archivos intervenidos para evitar silenciamiento opaco de errores.
  - Verificacion de formato (`dart format`), analisis (`flutter analyze`) y suite de pruebas.
- **Excluido (Out-of-Scope):**
  - Actualizacion de versiones mayores de dependencias en `pubspec.yaml` (`DEP-01`).
  - Refactorizaciones funcionales de P1-P8 no requeridas para la conformidad estatica de tipos o futuros.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5`.
  - Flutter SDK: `3.41.9` estable.
  - `flutter_lints`: `^6.0.0`.
- **Riesgo Tecnologico:**
  - No introduce dependencias externas ni codigo nativo.
  - Riesgo controlado: al reemplazar casts implicitos por narrowing explicito sobre JSON/datos dinamicos, se deben mantener exactamente los contratos funcionales y casos de borde existentes.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Test-First de Contrato de Configuracion
- [x] Crear `test/core/architecture/a2_us_0_11_strict_analyzer_options_test.dart` verificando la presencia explicita de `strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`, `discarded_futures` y `avoid_dynamic_calls` en `analysis_options.yaml` sin reglas globales en `ignore`.
- [x] Confirmar fallo inicial del test antes de modificar `analysis_options.yaml`.

### Paso 2: Activacion del Modo Strict y Diagnostico Completo
- [x] Actualizar `analysis_options.yaml` con `analyzer: language:` (`strict-casts`, `strict-inference`, `strict-raw-types`) y `linter: rules:` (`discarded_futures`, `avoid_dynamic_calls`).
- [x] Ejecutar `flutter analyze` para obtener inventario completo por directorio y categoria (819 hallazgos iniciales).

### Paso 3: Remediacion Sistematica por Directorios
- [x] Corregir `lib/core/` y `lib/app/`.
- [x] Corregir `lib/mcp/`, `bin/` y `scripts/`.
- [x] Corregir `lib/features/` (capas `domain/`, `data/`, `infrastructure/`, `presentation/`).
- [x] Corregir `integration_test/` y `test/`.

### Paso 4: Verificacion, Formato y PR
- [x] Ejecutar `dart format` sobre todos los archivos `.dart` tocados por la rama.
- [x] Verificar `flutter analyze` -> `No issues found!`.
- [x] Ejecutar pruebas contractuales (`test/core/architecture/`, `test/core/ci/`) y suites de `test/app/`, `test/core/`, `test/features/`, `test/mcp/`.
- [ ] Rebase si `origin/qa` avanzo con PR #390, push y apertura de PR hacia `qa` cerrando `#309`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** commit base de la rama `audit2/p0/us-0-5-e2e-real-del-servidor-mcp-y` (`8bb54df`) o `origin/qa` tras el merge de PR #390.
- **Mitigacion Inmediata:** reversion de la rama sin impacto sobre `qa`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Test-First creado antes de la correccion y pasando al cierre.
- [x] `analysis_options.yaml` con `strict-casts`, `strict-inference`, `strict-raw-types`, `discarded_futures` y `avoid_dynamic_calls` activos sin `ignore` global.
- [x] `flutter analyze` limpio (`No issues found!`).
- [x] `dart format --output=none --set-exit-if-changed` limpio en todos los archivos modificados.
- [x] Suites de prueba en verde sin emojis en codigo, tests, docs ni commits.
