# Plan de Implementacion: Ajustes de Motor DSP, FPS y Precision (A2-US-2.1)

## Metadatos del Plan
- **ID del Plan:** `PLAN-FASE2-A2US21-2026`
- **Titulo de la Implementacion:** `Conexion de ajustes de DSP, FPS y precision centesimal (Issue #325)`
- **Fase del Proyecto:** `Fase 2`
- **Estado:** `Completado`
- **Documento Funcional Base:** `doc_a2_us_2_1_dsp_fps_precision_settings.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Conectar los parametros tecnicos configurados en `StudioCustomizationsModal` (`centsPrecision`, `targetRenderFps`, motores DSP) a sus consumidores reales en `TunerViewModel`, `EssentialTunerPanel` y `AcousticTelemetryBus`, y marcar claramente las opciones no disponibles como YIN.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Metodo `formatCents` en `TunerViewModel` ligado a `centsPrecision`.
  - Control de tasa de refresco en `AcousticTelemetryBus` ligado a `targetRenderFps`.
  - Desactivacion y marcado explicito de YIN como no disponible en `StudioCustomizationsModal`.
  - Test de regresion en `test/features/customization/a2_us_2_1_dsp_fps_precision_settings_test.dart`.
- **Excluido (Out-of-Scope):**
  - Implementacion completa del algoritmo YIN (reservado para fases futuras).

---

## 2. Plan Paso a Paso de Ejecucion

- [x] Paso 1: Actualizar `AcousticTelemetryBus` para soportar `targetRenderFps` y limitacion de tasa de flushes.
- [x] Paso 2: Actualizar `TunerViewModel` para incluir `formatCents` y sincronizar `targetRenderFps` con el bus de telemetria.
- [x] Paso 3: Conectar `EssentialTunerPanel` al formateador de cents del ViewModel.
- [x] Paso 4: Actualizar `StudioCustomizationsModal` para deshabilitar y marcar YIN como no disponible.
- [x] Paso 5: Escribir y ejecutar test de regresion en `test/features/customization/a2_us_2_1_dsp_fps_precision_settings_test.dart`.
- [x] Paso 6: Validar con `flutter analyze` y pruebas unitarias.

---

## 3. Criterios de Aceptacion (Definition of Done)
- [x] Codigo adherido estrictamente a las reglas de `AGENTS.md`.
- [x] Cero emojis en codigo, comentarios, tests y documentacion.
- [x] Pruebas unitarias pasando al 100%.
- [x] Analisis estatico sin errores (`No issues found`).
