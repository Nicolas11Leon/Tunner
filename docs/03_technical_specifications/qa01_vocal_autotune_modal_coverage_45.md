# Especificación QA-01: cobertura modal Vocal AutoTune (paso 45)

- **ID del Documento:** DOC-QA01-2026-045
- **Título Oficial:** Cobertura de interacciones observables del modal Vocal AutoTune
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

Esta tranche amplía la cobertura automatizada de la presentación de Vocal AutoTune mediante interacciones de usuario verificables. El objetivo es ejercitar las rutas de presets, escala y controles de mezcla/corrección que hoy tienen cobertura parcial, preservando el comportamiento de producción.

El cambio se limita a pruebas widget y documentación QA-01; no modifica DSP, procesamiento de audio ni contratos del dominio.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El artefacto oficial del CI #1055 registra 402/471 líneas ejecutables cubiertas en `vocal_autotune_modal.dart` (85,35%). El suite UI existente valida render, preset Hard Tune, raíz D, bypass, mezcla, formantes y una acción postproducción, pero deja variantes observables sin ejecutar.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica cálculo acústico nuevo. Las pruebas verifican que la interfaz conserva raíz y tipo de escala al aplicar presets, y que muestra los valores configurados por el usuario sin alterar el procesamiento musical.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Elegir los presets Estudio Natural y Pop Suave debe actualizar la configuración del `TunerViewModel` y conservar la escala seleccionada.
- **REQ-02:** Elegir un tipo de escala debe actualizar `scaleType` y renderizar la tira cromática correspondiente.
- **REQ-03:** Cambiar velocidad de retune, intensidad y mezcla debe actualizar los valores correspondientes en `AutoTuneConfigEntity`.
- **REQ-04:** Cerrar el modal debe retirar su ruta de navegación sin dejar el widget montado.

### 3.2 Casos de Borde y Condiciones de Error

La selección de una escala con notas permitidas y no permitidas debe renderizar ambos estados visuales. Los sliders deben interactuarse dentro de su rango válido. No se modifica el comportamiento de captura ni se simula señal acústica.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. Se usa `AutoTuneConfigEntity` como estado observable.

### 4.2 Capa de Infraestructura / Datos

Sin cambios; los fakes ya existentes de servicios de pitch y metrónomo mantienen la prueba aislada del hardware.

### 4.3 Capa de Presentación

Se amplía `vocal_autotune_ui_test.dart` mediante interacción con widgets identificados por keys estables y comprobación de estado del view model.

## 5. Criterios de Rendimiento y Benchmarking

No cambia el camino de audio ni se añade trabajo de tiempo real. Los casos son widget tests deterministas.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Ejecutar la suite widget focal de Vocal AutoTune.
- [ ] Ejecutar análisis estático focal.
- [ ] Confirmar incremento de cobertura en LCOV de CI posterior al merge.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart`
2. `test/features/vocal_autotune/vocal_autotune_ui_test.dart`
3. Artefacto LCOV del CI posmerge #1591 / baseline PR #1055.
