# Plan QA-09: Fuzzing determinista de parsers musicales

- **ID del Plan:** `PLAN-GLOBAL-QA09-2026-009`
- **Título de la Implementación:** Fuzzing acotado de MusicXML, MIDI, ABC y Tunner DSL
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0312](../04_adrs/0312_deterministic_parser_mutation_fuzzing.md)
- **Documento Funcional Base:** [DOC-QA-09](../03_technical_specifications/parser_fuzzing_specification.md)
- **Caso de Uso:** [UC-288](../02_use_cases/288_uc_deterministic_parser_fuzzing.md)
- **Issue:** [QA-09 / #814](https://github.com/Nicolas11Leon/Tunner/issues/814)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Agregar una suite reproducible que alimente a los parsers de MusicXML, MIDI, ABC y Tunner DSL con truncamientos y mutaciones deterministas, y detecte excepciones inesperadas, resultados estructuralmente inválidos o consumo desproporcionado dentro de presupuestos pequeños de ejecución.

### 1.2 Límites del Alcance

- **Incluido:** semillas mínimas válidas, mutaciones deterministas de bytes/texto, truncamientos en límites seleccionados, límites de tamaño/iteraciones, validación del tipo de error permitido y documentación de reproducción.
- **Excluido:** fuzzer continuo no determinista, servicio externo, corpus con derechos de autor, cambios al lenguaje/formato, y fuzzing nativo de bibliotecas de terceros.

## 2. Análisis de Dependencias y Tecnologías

- **SDK:** usar el Dart/Flutter fijado por el repositorio y la suite `flutter_test` existente.
- **Dependencias:** ninguna nueva. El generador pseudoaleatorio de pruebas se implementa localmente con estado entero de 32 bits para repetir la secuencia en todas las plataformas.
- **Riesgo:** mutaciones válidas que expongan errores de parser. En tal caso se conserva la entrada como regresión mínima y se corrige el parser o se documenta el error de formato admitido.
- **Rendimiento:** ejecuciones pequeñas y deterministas; sin Isolate, I/O, red o temporizadores en producción.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y documentación
- [x] Leer AGENTS.md y las plantillas canónicas.
- [x] Definir semillas, mutaciones, límites y errores permitidos en DOC-QA-09.
- [x] Formalizar el caso de uso UC-288 y decisión ADR-0312.

### Paso 2: Suite de fuzzing
- [x] Implementar generador determinista y mutadores con tamaño acotado.
- [x] Ejecutar los cuatro parsers de forma aislada con las semillas y entradas mutadas.
- [x] Aceptar únicamente resultados normales o errores de formato documentados; fallar ante RangeError, StateError, errores de tipo, aserciones o bloqueos.
- [x] Validar invariantes del resultado y reducir entradas que revelen un defecto.

### Paso 3: Integración y cierre
- [x] Ejecutar pruebas dirigidas, analyzer, formato, import graph/Tarjan y límites de arquitectura.
- [x] Comprobar que cada parser procesa el corpus con el timeout fijado de 10 s y ajustar el volumen sin quitar clases de mutación.
- [x] Actualizar los índices de caso de uso y ADR.
- [ ] Ejecutar la suite CI completa y actualizar issue/PR con evidencia remota.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `ee741382`, base `origin/qa` de este worktree.
- **Mitigación:** revertir la prueba y documentación de QA-09; los parsers de producción no cambian salvo que el fuzzing revele un defecto reproducible, que deberá revertirse por separado si causa regresión.

## 5. Criterios de Aceptación

- [ ] Probar MusicXML, MIDI, ABC y Tunner DSL con semillas válidas, truncadas y mutadas usando secuencia reproducible.
- [ ] Restringir tamaño y cantidad de entradas y mantener el tiempo adecuado para CI.
- [ ] Rechazar de forma explícita errores inesperados y comprobar invariantes cuando haya resultado válido.
- [ ] Cero regresiones, `flutter analyze --no-pub` limpio y CI completo verde.
- [ ] ADR-0312, DOC-QA-09, UC-288 y este plan describen el comportamiento y límites.
- [ ] PR independiente hacia `qa` enlazado a `Closes #814`.
