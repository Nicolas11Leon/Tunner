# Plan de Implementación: DSL Validado, Ampliado y Compilable a Partitura (US 5.9)

- **ID del Plan:** `PLAN-FASE5-DSL-US-5-9-2026`
- **Título de la Implementación:** `DSL validado, ampliado y compilable a partitura`
- **Fase del Proyecto:** `Fase 5`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `docs/04_adrs/0249_validated_compilable_dsl_ast_to_score.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_9_validated_compilable_dsl.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Desarrollar el validador semántico, la expansión de la gramática DSL, la integración con `PitchConverter` y el compilador de AST a `FullSongScore` / `HierarchicalScore`.

### 1.2 Límites del Alcance
- **Incluido:** Lexer, parser, semantic validator, compiler, test suite, documentación, ADR, caso de uso.
- **Excluido:** Interfaz gráfica de edición avanzada de partituras (manejada por otros módulos).

---

## 2. Plan Paso a Paso de Ejecución

- [x] Paso 1: Redacción de documentación técnica, plan, ADR y caso de uso.
- [ ] Paso 2: Escritura de la suite de pruebas en `test/features/dsl/a2_us_5_9_dsl_compiler_test.dart`.
- [ ] Paso 3: Ampliación de tokens, nodos AST, parser y lexer en `lib/core/dsl/`.
- [ ] Paso 4: Implementación de `TunnerDslSemanticValidator` y `TunnerDslCompiler`.
- [ ] Paso 5: Ejecución de pruebas y validación completa del compilador.
