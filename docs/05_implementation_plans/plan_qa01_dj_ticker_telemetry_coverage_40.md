# Plan QA-01: cobertura de ticker y telemetría DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-DJ-TICKER-2026-040`
- **Título de la Implementación:** Pruebas para `DjVmTickerTelemetryController`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-040](../03_technical_specifications/qa01_dj_ticker_telemetry_coverage_40.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar cobertura de `dj_vm_ticker_telemetry_controller.dart`, actualmente en 37/99 líneas según LCOV oficial del PR #1040, validando reloj, señalización y captura con dependencias deterministas.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Suite unitaria directa, especificación, plan y tracker QA-01.
- **Excluido (Out-of-Scope):** Cambios productivos, hardware, dependencias, DSP nuevo y refactors de arquitectura.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK fijado por el proyecto; dependencias existentes.
- **Riesgo Tecnológico:** Sin FFI ni plugins nuevos; timer controlado por el harness de tests.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Auditoría

- [x] Confirmar baseline 37/99 y ausencia de suite directa.
- [x] Revisar rutas de fase, publicación, decks, automix y grabación.

### Paso 2: Pruebas de comportamiento

- [x] Cubrir telemetría visible/oculta/dispuesta, rangos de fase e inicialización antes/después de dispose.
- [x] Cubrir avance de dos decks, tick inactivo y grabación con buffer en memoria.

### Paso 3: Verificación y ciclo CI

- [x] Suite focal 6/6; LCOV focal 72/99; analyzer, formato, tamaño (112 LOC) y `git diff --check` limpios.
- [ ] Confirmar CI y secret scan verdes; diagnosticar y corregir fallos reproducibles.
- [ ] Integrar en `qa` tras gates verdes y registrar LCOV post-merge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` tras PR #1040, commit `9f1654d7ac034bae5f4399f974e05fc80dae28d2`.
- **Mitigación Inmediata:** Retirar suite y documentos; sin cambios productivos.

## 5. Criterios de Aceptación

- [ ] Tests deterministas, sin esperas activas ni hardware.
- [ ] CI y secret scan del PR pasan todos los checks.
- [ ] LCOV oficial pre/post-merge y tracker QA-01 actualizados; #810 permanece abierta hasta 90%.
