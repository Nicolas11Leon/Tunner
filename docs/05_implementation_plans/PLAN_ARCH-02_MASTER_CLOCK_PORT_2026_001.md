# Plan de implementación: validar el puerto de transporte del reloj maestro

## Metadatos del Plan

- **ID del Plan:** `PLAN-Global-ARCH-02-2026-001`
- **Título de la Implementación:** Validación de aislamiento del reloj maestro
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR: Puerto de transporte del reloj maestro](../04_adrs/clock_transport_port_arch02.md)
- **Documento Funcional Base:** [Especificación del puerto de transporte](../03_technical_specifications/arch_02_master_clock_transport_port.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Confirmar que `StudioMasterClockService` consume un puerto del núcleo y eliminar del allowlist la dependencia directa con `NativeSequencerFfi` si el grafo actual ya no la contiene.

### 1.2 Límites del Alcance

- **Incluido:** prueba del puerto existente, deuda arquitectónica ARCH-02 y documentación de la decisión ya implementada.
- **Excluido:** cambiar comportamiento de transporte, cambiar APIs públicas o mover el adaptador FFI.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** sin cambios de dependencias; se utilizan Dart/Flutter y el analizador ya configurados por el repositorio.
- **Riesgo Tecnológico:** no introduce FFI ni afecta el procesamiento de audio; elimina únicamente una excepción obsoleta del análisis estático.

## 3. Plan Paso a Paso de Ejecución

1. Verificar el puerto `ISequencerTransportPort`, su implementación y las pruebas del reloj.
2. Comprobar que el grafo de imports ya no reporta la dependencia listada como ARCH-02.
3. Retirar solo la entrada obsoleta del allowlist y actualizar ADR/especificación con el estado entregado.
4. Ejecutar la prueba del puerto, la suite de arquitectura y análisis estático pertinente.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base de `qa` utilizado por esta rama.
- **Mitigación Inmediata:** revertir el commit si el análisis detecta una dependencia todavía presente.

## 5. Criterios de Aceptación

- [x] El reloj depende solo de `ISequencerTransportPort`.
- [x] La suite de arquitectura confirma que no existe la violación ARCH-02.
- [x] Las pruebas del reloj y el análisis estático pertinente pasan.
- [x] La documentación refleja la implementación existente y el ADR queda aceptado.
