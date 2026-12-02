# Plan de Implementación: A2-US-3.6 Escalas y Ejercicios con Deletreo Diatónico y Armadura

- **ID del Plan:** PLAN-FASE3-US-3-6-2026-001
- **Título de la Implementación:** Corrección y refactorización del generador algorítmico de escalas y ejercicios basado en teoría diatónica estricta (`Scale` y `Key`)
- **Fase del Proyecto:** Fase 3 (Pedagogía y Teoría Musical)
- **Estado:** Aprobado
- **ADR Relacionado:** [0229_diatonic_scales_and_exercise_generator.md](../04_adrs/0229_diatonic_scales_and_exercise_generator.md)
- **Documento Funcional Base:** [DOC_A2_US_3_6_diatonic_scales_and_exercises.md](../03_technical_specifications/DOC_A2_US_3_6_diatonic_scales_and_exercises.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Refactorizar `AlgorithmicExerciseGenerator` para que construya todas sus notas y escalas utilizando las entidades canónicas `Scale` y `Key` del dominio de teoría (`package:tunner/core/domain/theory/theory.dart`), resolviendo los defectos de enarmonía (como generar `Reb5` en vez de `Do#5` en Re menor armónica o `Fa5` en vez de `E#5` en Fa# mayor), soportando armaduras dinámicas (`key.fifths`) y compases configurables (`TimeSignature`).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Modificación de `AlgorithmicExerciseGenerator` en `lib/features/exercise_generator/domain/algorithmic_exercise_generator.dart`.
  - Inclusión de parámetros opcionales de compás (`TimeSignature`) en `generate(...)`.
  - Creación del test de regresión en `test/features/pedagogy/a2_us_3_6_diatonic_scales_and_exercises_test.dart`.
  - Creación de documentación técnica y ADR.
- **Excluido (Out-of-Scope):**
  - Cambios en la interfaz gráfica del generador de ejercicios (ExerciseGeneratorModal).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK estable.
- **Riesgo Tecnológico:**
  - Cero dependencias nativas o FFI. Uso exclusivo de teoría pura en Dart.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Creación de Pruebas de Regresión
- [x] Escribir `test/features/pedagogy/a2_us_3_6_diatonic_scales_and_exercises_test.dart` reproduciendo los fallos reportados de enarmonía y armadura fija.

### Paso 2: Refactorización de `AlgorithmicExerciseGenerator`
- [x] Integrar `Scale`, `Key`, `KeyMode` y `TimeSignature` desde `package:tunner/core/domain/theory/theory.dart` (usando `hide TimeSignature` si es necesario).
- [x] Construir escalas musicales mediante `Scale(Key(tonic, mode), octave: startOctave)` para cada `ExerciseType` (mayor, menor natural, menor armónica, menor melódica, pentatónica, arpegios, terceras, tonos largos).
- [x] Soportar compás configurable en `generate(...)` con valor por defecto `TimeSignature.commonTime44`.

### Paso 3: Verificación y Pruebas
- [x] Ejecutar `dart format` solo en los archivos modificados/creados.
- [x] Ejecutar análisis estático y pruebas unitarias.

---

## 4. Criterios de Aceptación (Definition of Done)
- [x] Pruebas de regresión pasando exitosamente.
- [x] Cero errores en análisis estático.
- [x] Documentación técnica y ADR redactados sin emojis.
