# ADR: Puerto de transporte del reloj maestro

- **Estado:** Propuesto
- **Fecha:** 2026-12-10

## Contexto

El reloj maestro de `core` depende directamente de la implementación FFI del secuenciador ubicada en `features`, lo que rompe el aislamiento del núcleo.

## Decisión

Definir en `core/audio/domain` un puerto para disponibilidad, tempo, compás y transporte. El contrato de secuenciador sample-accurate lo implementa y el reloj depende exclusivamente de este puerto.

## Consecuencias

El reloj puede probarse con un doble puro y no conoce implementaciones FFI. El contrato de la funcionalidad depende del núcleo; los códigos de resultado y las guardas existentes se conservan.
