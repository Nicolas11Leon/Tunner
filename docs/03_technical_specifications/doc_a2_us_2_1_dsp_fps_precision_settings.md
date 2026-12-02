# Documentacion Tecnica: Ajustes de Motor DSP, FPS y Precision Conectados u Ocultos (A2-US-2.1)

## Metadatos del Documento
- **ID del Documento:** `DOC-TUNER-2026-A2US21`
- **Titulo Oficial:** `Ajustes de motor DSP, FPS y precision conectados u ocultos (Issue #325)`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Fase Asociada:** `Fase 2`
- **Autor / Revisor Principal:** `Equipo de Arquitectura y DSP Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)
La historia de usuario A2-US-2.1 resuelve el hallazgo UI-08 en el cual los parametros de personalizacion tecnica (`centsPrecision`, `targetRenderFps` y seleccion de motor DSP) unicamente se persistian en `TunerViewModel` sin conexion real a la tuberia de renderizado y formateo visual. Este documento detalla la conexion de `centsPrecision` al formateo de cents en las vistas de afinador, la sincronizacion de `targetRenderFps` con el `AcousticTelemetryBus` para limitar el intervalo de coalescencia por vsync, y la marcacion explicita del motor YIN como no disponible en esta build.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
En versiones previas, la interfaz de personalizacion (`StudioCustomizationsModal`) permitia modificar la precision centesimal, la tasa de refresco grafico y el motor DSP, mostrando un mensaje generico de configuracion aplicada. Sin embargo:
1. El formateo de cents en `EssentialTunerPanel` utilizaba un numero fijo de decimales (`toStringAsFixed(1)`) ignorando `centsPrecision`.
2. El `AcousticTelemetryBus` ignoraba `targetRenderFps`, ejecutando siempre a la cadencia predeterminada de vsync.
3. El motor YIN aparecia seleccionable sin estar implementado en el backend nativo.

### 2.2 Fundamento Teorico
La precision centesimal define la tolerancia y el redondeo visual para la desviacion de tono:
$$\Delta c = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right)$$
Con `centsPrecision <= 0.15`, se muestran 2 decimales para maxima precision en nivel conservatorio; con valores mayores, se muestra 1 decimal.
El control de FPS limita la tasa de flushes en el bus de telemetria:
$$\text{Intervalo Minimo (ms)} = \frac{1000}{\text{targetRenderFps}}$$

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos y Comportamiento
- **REQ-01:** `centsPrecision` configurado en `TunerViewModel` determina directamente el numero de decimales mostrados en los componentes de afinador (`formatCents`).
- **REQ-02:** `targetRenderFps` configurado por el usuario ajusta el intervalo minimo de coalescencia en `AcousticTelemetryBus`.
- **REQ-03:** El motor YIN esta marcado explicitamente como no disponible en la interfaz de personalizacion con bloqueo de seleccion y advertencia informativa.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio / Presentacion
- `TunerViewModel`: expone `formatCents(double cents)` y comunica `targetRenderFps` a `AcousticTelemetryBus`.
- `AcousticTelemetryBus`: implementa limitacion de tasa basada en `targetRenderFps`.
- `StudioCustomizationsModal`: desactiva YIN y aclara su disponibilidad futura.

---

## 5. Plan de Pruebas y Validacion (QA)
- [x] Prueba unitaria de regresion en `test/features/customization/a2_us_2_1_dsp_fps_precision_settings_test.dart`.
- [x] Ejecucion de `flutter analyze` sin advertencias.
- [x] Pruebas unitarias de pasantes y arquitectura pasando al 100%.
