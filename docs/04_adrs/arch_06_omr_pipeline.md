# ADR ARCH-06: Etapas del reconocimiento OMR

- **Estado:** Propuesto
- **Fecha:** 2026-12-11
- **Fase:** Global

## Contexto
El motor OMR reúne detección de pentagramas, reconocimiento gráfico y reconstrucción musical en una sola unidad. La API existente debe permanecer compatible.

## Decisión
Separar las etapas en bibliotecas Dart puras, manteniendo `VectorOmrEngine` como fachada y los modelos existentes accesibles por su importación original. Conservar algoritmos y orden de procesamiento. Verificar cada extracción antes de continuar.

## Consecuencias
Los componentes pueden verificarse aisladamente; los datos compartidos deben tener contratos explícitos. No se introducen dependencias ni trabajo en red. La migración debe evitar cambios observables en errores y resultados.
