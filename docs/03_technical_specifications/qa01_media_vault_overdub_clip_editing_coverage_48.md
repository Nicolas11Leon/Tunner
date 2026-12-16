# Especificación QA-01: controles de overdub y edición de clips (paso 48)

- **ID del Documento:** DOC-QA01-2026-048
- **Título Oficial:** Cobertura de controles de overdub y edición de clips en Media Vault
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo (Executive Summary)

Esta tranche cubre los controles de captura de overdub y las operaciones de edición no destructiva de clips del Media Vault. Las pruebas verifican callbacks de interfaz y los cambios de estado del ViewModel, incluidos límites de zoom y altura de pista.

Se usan servicios falsos en memoria; no se accede a dispositivos de audio reales ni se modifica el motor de reproducción.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV del PR #1058 reporta `media_vault_overdub_controls.dart` en 3/31 y `media_vault_clip_editing.dart` en 10/25. Las rutas no cubiertas incluyen diálogo de calibración, selección de conteo, acciones de captura y mutaciones de split, ganancia, polaridad y fades.

### 2.2 Fundamento Teórico / Físico / Musical

Los límites visuales de altura son 56–160 px y zoom 30–240 px/s. El conteo de overdub está limitado a 0–2 compases y la calibración reporta retardo y correlación del servicio. Estas pruebas verifican los límites/callbacks existentes, sin introducir constantes o cálculos acústicos.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Los controles de overdub no se renderizan cuando no hay servicio de overdub.
- **REQ-02:** Seleccionar conteo actualiza barras; calibración se ejecuta solo tras confirmación y Cancelar no inicia la medición.
- **REQ-03:** La acción de grabación se despacha según el estado de conteo/toma y queda deshabilitada durante reproducción o una operación ocupada.
- **REQ-04:** Zoom y altura rechazan valores no finitos y limitan entradas finitas al rango admitido.
- **REQ-05:** Split, mix y fades modifican solo el clip objetivo y notifican cambios de estado.

### 3.2 Casos de Borde y Condiciones de Error

Se cubren servicio ausente, cancelación de calibración, dispositivo ocupado/reproducción, valores no finitos, alturas/zoom fuera de rango y edición de un clip válido. Los servicios de audio se simulan con fakes; ninguna prueba requiere hardware.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `TimelineProjectEntity`, `TimelineClipEntity`, `ClipFadeEnvelope` y `VaultLoopbackProfile`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Se inyectan `IVaultOverdubService` e `IMediaIoService` fakes que registran operaciones y devuelven datos deterministas.

### 4.3 Capa de Presentación (Presentation Layer)

`MediaVaultOverdubControls` se prueba en Flutter con `MaterialApp` y diálogos; las operaciones de edición se llaman sobre `MediaVaultViewModel` y se validan mediante el estado de timeline.

## 5. Criterios de Rendimiento y Benchmarking

No se altera captura, mezcla ni reproducción en producción. Las pruebas permanecen locales, sin esperas periódicas ni dependencias externas.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Suites focales de controles y edición aprobadas.
- [ ] Analyzer, formato y `git diff --check` limpios.
- [ ] LCOV oficial de PR y CI posmerge registrados antes de continuar.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/media_vault/presentation/media_vault_overdub_controls.dart`
2. `lib/features/media_vault/presentation/media_vault_clip_editing.dart`
3. `lib/features/media_vault/presentation/media_vault_overdub.dart`
4. LCOV oficial del PR #1058.
