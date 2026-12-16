# Especificación técnica: puerto de transporte del reloj maestro

- **ID del Documento:** DOC-ARCH-2026-CLOCKPORT
- **Título Oficial:** Puerto de transporte del secuenciador para el reloj maestro
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-10
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor

## 1. Resumen Ejecutivo

El reloj maestro depende del contrato `ISequencerTransportPort` del núcleo y no importa la implementación FFI de una funcionalidad concreta. Esta especificación registra la solución ya integrada y su verificación arquitectónica.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
La deuda registrada en el allowlist afirmaba que la infraestructura de audio del núcleo importaba directamente `features/audio_synthesizer`. La implementación vigente inyecta `ISequencerTransportPort` desde `core/audio/domain`; por tanto, la excepción ARCH-02 debe retirarse tras validar el grafo.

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
- Verificar con `import_graph_architecture_test.dart` que la dependencia directa obsoleta no aparece en el grafo ni en el allowlist.
- Ejecutar análisis y regresiones del reloj y secuenciador.

## 7. Referencias Técnicas y Bibliografía
- Contrato `ISampleAccurateSequencer` y hallazgo ARCH-02 del backlog maestro.
