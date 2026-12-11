# DSP-04: transiciones de ganancia y silencio

- **ID del Documento:** DOC-DSP-2026-650
- **Título Oficial:** Suavizado de controles de mezcla
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

**Bloqueo de integración:** la implementación actual modifica la ABI de `TunnerSequencer` y excede el límite de LOC. Véase la [auditoría](../05_audits/dsp_04_loc_abi_blocker.md).

## 1. Resumen Ejecutivo

La variación abrupta de un control de amplitud puede causar un clic. Las transiciones distribuyen el cambio en muestras sucesivas sin bloquear el callback.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Las rampas existentes admiten duración cero y los controles mute y solo conmutan inmediatamente. La duración debe persistir entre bloques y un nuevo objetivo debe comenzar en el valor alcanzado.

### 2.2 Fundamento Teórico / Físico / Musical
Para frecuencia de muestreo fs y duración T, N = max(1, round(fs × T)), y g[k] = g0 + k × (g1 − g0)/N. Se fija exactamente g1 al finalizar. La duración mínima de 5 ms corresponde a la transición de bypass ya usada en el motor y a 240 muestras a 48 kHz; reduce el salto por muestra a 1/240 de una transición unitaria. No garantiza ausencia perceptual de clics para toda señal o cambio de fuente.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Aplicar una transición de al menos 5 ms a cambios de ganancia y conmutaciones de audibilidad; preservar duraciones mayores solicitadas.
- **REQ-02:** Usar el mismo factor para ambos canales y mantener el estado entre bloques y cambios sucesivos.
- **REQ-03:** No asignar memoria ni bloquear en la ruta de audio.

### 3.2 Casos de Borde y Condiciones de Error
Los objetivos no finitos se rechazan o limitan según el contrato existente. Un objetivo nuevo interrumpe la rampa desde el valor corriente. Mute mantiene el avance temporal de la fuente; pausa conserva su semántica independiente.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio
Sin cambios de entidades ni contratos Dart.

### 4.2 Capa de Infraestructura / Datos
Rampas lineales persistentes y preasignadas por control, evaluadas por frame en el motor nativo. El cue físico no tiene ruta de audio propia implementada en C11; sus controles de mezcla existentes usan rutas de pista y bus.

### 4.3 Capa de Presentación
Sin cambios de UI.

## 5. Criterios de Rendimiento y Benchmarking

Tiempo y memoria acotados por frame y número fijo de pistas/buses/clips; sin heap ni mutex en callback. La rampa no introduce un buffer ni latencia de transporte, pero difiere el asentamiento 5 ms.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Continuidad, destino, estéreo, límites de bloque y retarget.
- [ ] Ganancia, mute/solo y audio sintético en distintas frecuencias de muestreo.
- [ ] Sonda de asignaciones y bloqueos del callback; regresiones Flutter disponibles.

## 7. Referencias Técnicas y Bibliografía

1. [Audio Volume Ramping, Switchboard](https://docs.switchboard.audio/ramping/).
2. [Volume Control Module Architecture, Sound Open Firmware](https://thesofproject.github.io/latest/developer_guides/firmware/volume_module.html).
