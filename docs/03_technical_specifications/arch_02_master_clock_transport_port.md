# Especificación técnica: puerto de transporte del reloj maestro

- **ID del Documento:** DOC-ARCH-2026-CLOCKPORT
- **Título Oficial:** Puerto de transporte del secuenciador para el reloj maestro
- **Estado:** Review
- **Fecha de Creación:** 2026-12-10
- **Última Modificación:** 2026-12-10
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor

## 1. Resumen Ejecutivo

El reloj maestro depende de un contrato de transporte del núcleo, sin importar la implementación FFI de una funcionalidad concreta.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
La infraestructura de audio del núcleo importa directamente `features/audio_synthesizer`, en contra de la regla de aislamiento entre módulos.

### 2.2 Fundamento Teórico / Físico / Musical
El puerto solo abstrae comandos existentes; no cambia el cálculo de fase, tempo o compás.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** El reloj sincroniza tempo, compás y transporte mediante un contrato de `core/audio/domain`.
- **REQ-02:** El secuenciador nativo existente implementa el contrato y conserva sus códigos de resultado.
- **REQ-03:** Un secuenciador no disponible no recibe comandos.

### 3.2 Casos de Borde y Condiciones de Error
El reloj sigue funcionando sin secuenciador o con un secuenciador no disponible; los comandos mantienen su comportamiento anterior.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
`ISequencerTransportPort` declara disponibilidad, tempo, compás y comandos de transporte.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
El reloj recibe el puerto. El contrato de secuenciador de audio amplía este puerto y su implementación FFI lo satisface.

### 4.3 Capa de Presentación (Presentation Layer)
Sin cambios.

## 5. Criterios de Rendimiento y Benchmarking
No se agregan temporizadores, asignaciones por muestra ni trabajo DSP.

## 6. Plan de Pruebas y Validación (QA)
- Verificar inicialización, tempo, compás, play, pause y stop mediante un puerto falso.
- Verificar ausencia de comandos para un puerto no disponible.
- Ejecutar análisis y regresiones del reloj y secuenciador cuando el entorno lo permita.

## 7. Referencias Técnicas y Bibliografía
- Contrato `ISampleAccurateSequencer` y hallazgo ARCH-02 del backlog maestro.
