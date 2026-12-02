# Architecture Decision Record (ADR-0229): Diatonic Scales and Exercise Generator Refactoring

- **ID del ADR:** ADR-0229
- **Título:** Refactorización del Generador de Ejercicios y Escalas hacia Teoría Diatórica Estricta (`Scale` y `Key`)
- **Estado:** Accepted
- **Fecha:** 2026-12-02
- **Fase Asociada:** Fase 3

---

## 1. Contexto y Problema
El generador algorítmico de ejercicios musicales (`AlgorithmicExerciseGenerator`) utilizaba proyecciones cromáticas basadas en offsets de semitonos y conversión MIDI genérica. Esto producía fallos graves de ortografía musical (enarmonías incorrectas como `Reb5` en lugar de `Do#5` en Re menor armónica o `Fa5` en lugar de `E#5` en Fa# mayor), armaduras fijas y compases rígidos.

## 2. Decisión
Refactorizar `AlgorithmicExerciseGenerator` para que construya todas sus escalas y patrones musicales exclusivamente a través de las entidades canónicas `Scale` y `Key` del paquete `package:tunner/core/domain/theory/theory.dart`, calculando dinámicamente la armadura (`key.fifths`) y permitiendo un compás configurable (`TimeSignature`).

## 3. Consecuencias
- **Positivas:** Corrección ortográfica musical absoluta (deletreo diatónico estricto), soporte completo de armaduras y compases flexibles, mayor robustez pedagógica.
- **Negativas:** Ninguna relevante; acoplamiento limpio con el modelo teórico existente.
