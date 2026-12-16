# Plan QA-01: overdub y edición de clips Media Vault (paso 48)

- **ID del Plan:** PLAN-GLOBAL-QA01-MEDIA-VAULT-2026-048
- **Título de la Implementación:** Cubrir overdub UI y edición no destructiva de clips
- **Fase del Proyecto:** Global
- **Estado:** En Verificación CI
- **ADR Relacionado:** N/A; no se cambia arquitectura
- **Documento Funcional Base:** [Especificación del paso 48](../03_technical_specifications/qa01_media_vault_overdub_clip_editing_coverage_48.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar cobertura de controles de overdub (3/31) y edición de clips (10/25) mediante pruebas widget y de ViewModel que ejerciten estados reales con dependencias falsas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Probar disponibilidad, calibración, conteo y rechazo de inicio sin acompañamiento audible en `MediaVaultOverdubControls`.
  - Probar límites de zoom/altura y split/mix/fades en `MediaVaultClipEditing`.
  - Registrar resultados oficiales en el plan QA-01.
- **Excluido (Out-of-Scope):**
  - Modificar DSP, motor de playback, contratos o políticas de mezcla.
  - Usar micrófono/dispositivos reales o alterar archivos del usuario.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart del CI; no se agregan paquetes.
- **Riesgo Tecnológico:** No hay FFI, nueva dependencia ni trabajo en tiempo real. La UI usa fakes asíncronos deterministas.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
- [x] Reutilizar entidades y contratos existentes sin cambios.

### Paso 2: Capa de Infraestructura / Datos
- [x] Crear un fake local del servicio de overdub.

### Paso 3: Capa de Presentación
- [x] Probar confirmación/cancelación de calibración, selección de conteo y rechazo de inicio sin pista audible.
- [x] Probar mutaciones de clips, clamps y entradas no finitas.
- [x] Reutilizar la suite `vault12_overdub_viewmodel_test.dart` para inicio y cierre de toma; el callback del botón de cierre no pudo estabilizarse dentro del harness widget porque la preparación de mixdown queda pendiente.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Ejecutar suites focales y análisis estático.
- [x] LCOV local posterior a las suites: overdub `30/31`; edición `25/25`.
- [ ] Revisar CI, secret scan y LCOV oficial; corregir errores antes de merge.
- [ ] Actualizar tracker y mantener QA-01 abierto hasta 90%.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `2bef50b6230c7a5db279ad600ab503b73cb74f7f` (merge de PR #1058).
- **Mitigación Inmediata:** Revertir pruebas y documentación de la tranche si ocasionan inestabilidad.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Cambios conformes a `AGENTS.md`.
- [x] Suites focales y análisis estático pasan.
- [ ] Tracker registra la cobertura oficial observada.
- [ ] CI y secret scan pasan; PR integrada por squash a `qa`.
