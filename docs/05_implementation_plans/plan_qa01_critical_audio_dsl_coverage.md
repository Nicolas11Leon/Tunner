# PLAN-GLOBAL-QA01-2026-870 — Cobertura de audio y DSL

- Fase: Fase 4
- Estado: En Progreso
- ADR: N/A
- Documento funcional: ../03_technical_specifications/qa01_critical_audio_dsl_coverage.md

## 1. Alcance
Añadir pruebas de contratos existentes en audio, terminal y DSL.

## 2. Dependencias
Flutter y Dart del proyecto; sin dependencias nuevas.

## 3. Ejecución
1. Identificar líneas sin ejecutar en LCOV.
2. Añadir escenarios válidos e inválidos con servicios en memoria.
3. Ejecutar pruebas, análisis y controles de CI.
4. Recalcular la cobertura en CI.

## 4. Rollback
Revertir las pruebas y documentos del cambio. Base: 1d9a5823.

## 5. Aceptación
- [ ] Pruebas nuevas y análisis en verde.
- [ ] CI sin regresiones.
- [ ] #810 permanece abierto hasta medir al menos 90% en core y features.

Se incluyen también exportaciones MIDI de varias partes y valores predeterminados para validar la serialización.
