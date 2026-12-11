# ADR: Puerto de motor nativo de la matriz de audio

- **Estado:** Propuesto
- **Fecha:** 2026-12-11

## Contexto
La matriz del núcleo importa el motor FFI y el adaptador de salida de una funcionalidad, comprometiendo aislamiento y compilación headless.

## Decisión
Definir contratos de motor y proveedor en dominio. El motor FFI implementa el primero y el adaptador de salida expone el motor mediante el segundo. La inyección explícita tiene prioridad.

## Consecuencias
La matriz conserva detección automática y controles nativos sin conocer clases de features. Los implementadores de adaptadores deben satisfacer los contratos del núcleo.
