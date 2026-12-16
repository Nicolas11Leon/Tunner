# Especificación técnica: cobertura de transiciones A/B de Vocal AutoTune

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-09`
- **Título Oficial:** Cobertura de las transiciones A/B de Vocal AutoTune
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-15`
- **Última Modificación:** `2026-12-15`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

La suite de presentación de Vocal AutoTune debe comprobar que el control A/B permite comparar la señal seca con la señal procesada y regresar al nivel de mezcla previo. La selección de un preset o un ajuste positivo del control Dry/Wet debe cancelar el estado de bypass. El switch de preservación de formantes debe actualizar la configuración DSP observable.

Esta especificación cubre exclusivamente transiciones observables del modal. No modifica la cadena DSP, el modelo de afinación ni la política de procesamiento de audio.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La línea base LCOV de CI #1527 reporta `vocal_autotune_modal.dart` en 392/471 líneas. Las pruebas de interfaz existentes comprueban activación del motor, selección de preset, escala, afinación de una toma y apertura del modal, pero no validan las transiciones A/B ni la conservación del nivel húmedo al restaurar la señal procesada.

### 2.2 Fundamento Teórico / Físico / Musical

El control A/B compara la toma original (mezcla seca igual a cero) con la salida corregida. Al restaurar, se recupera la mezcla húmeda guardada; no se deriva una nueva ganancia ni se altera la frecuencia fundamental. La prueba valida estado y configuración, no mide señal acústica.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Activar bypass A/B debe fijar `leadVocalMix` en `0.0` y presentar el estado de escucha original.
- **REQ-02:** Desactivar bypass debe restaurar la mezcla húmeda anterior; si el nivel previo era cero, debe usar el valor seguro `1.0`.
- **REQ-03:** Elegir un preset durante bypass debe salir del estado A/B original y aplicar íntegramente la configuración del preset.
- **REQ-04:** Ajustar Dry/Wet a una mezcla positiva desde bypass debe regresar al estado wet.
- **REQ-05:** El switch de preservación de formantes debe actualizar la configuración observable del view model.
- **REQ-06:** Las transiciones deben ser comprobables desde la interfaz sin acceso a estado privado del widget.

### 3.2 Casos de Borde y Condiciones de Error

- Mezcla húmeda previa positiva: conservar el valor exacto al regresar de bypass.
- Mezcla húmeda previa en cero: restaurar el valor seguro `1.0`.
- Selección de preset mientras bypass está activo: el preset sustituye la configuración anterior.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se usa `AutoTuneConfigEntity` como configuración inmutable. No se agregan entidades ni dependencias.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No aplica: no hay captura, transcodificación ni acceso a hardware en estas pruebas.

### 4.3 Capa de Presentación (Presentation Layer)

Las pruebas widget interactúan con `VocalAutoTuneModal`, observan la configuración pública del `TunerViewModel` y comprueban las etiquetas visibles del control A/B.

## 5. Criterios de Rendimiento y Benchmarking

No se altera el rendimiento de audio ni se añade trabajo por frame. La validación es determinista y no requiere benchmark.

## 6. Plan de Pruebas y Validación (QA)

- [x] Transición wet → dry → wet conserva la mezcla configurada.
- [x] Mezcla inicialmente nula/cerosegura restaura el valor por defecto.
- [x] Seleccionar preset desde bypass restablece el estado wet y la configuración del preset.
- [x] Slider Dry/Wet positivo desde bypass devuelve el modal a estado wet.
- [x] Switch de preservación de formantes actualiza el valor de configuración.
- [x] Suite focal 12/12, `flutter analyze --no-pub`, formato y `git diff --check` aprobados.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart`
2. `lib/features/vocal_autotune/domain/autotune_config_entity.dart`
3. LCOV del artefacto de CI #1527.
