# ADR: Puerto de transporte del reloj maestro

- **Estado:** Aceptado
- **Fecha:** 2026-12-10

## Contexto

El reloj maestro de `core` debe coordinar el transporte sin depender de la implementación FFI del secuenciador ubicada en `features`.

## Decisión

Definir en `core/audio/domain` el puerto `ISequencerTransportPort` para disponibilidad, tempo, compás y transporte. El contrato de secuenciador sample-accurate lo implementa y `StudioMasterClockService` depende exclusivamente de este puerto.

## Consecuencias

El reloj puede probarse con un doble puro y no conoce implementaciones FFI. La implementación y sus pruebas están en el repositorio; el análisis del grafo ya no debe permitir como deuda la dependencia directa que originó esta decisión. Los códigos de resultado y las guardas existentes se conservan.
