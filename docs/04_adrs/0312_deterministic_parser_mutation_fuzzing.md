# ADR-0312: Fuzzing determinista de parsers musicales

- **Estado:** Aceptado
- **Fecha:** 2026-12-14
- **Decisores:** Tunner Core Team
- **Issue:** QA-09 / #814
- **Plan:** [PLAN-GLOBAL-QA09-2026-009](../05_implementation_plans/plan_qa09_parser_fuzzing.md)
- **Especificación:** [DOC-QA-09](../03_technical_specifications/parser_fuzzing_specification.md)

## Contexto

MusicXML, MIDI, ABC y Tunner DSL aceptan contenido externo y tienen suites unitarias con ejemplos dirigidos. Las pruebas ordinarias no exploran con repetibilidad fallos producidos por truncamientos, longitudes inconsistentes y mutaciones cercanas a límites sintácticos. Un fuzzer abierto o no determinista dentro de CI aumentaría duración y dificultaría reproducir fallos.

## Decisión

Implementar un corpus de mutación determinista en `test/` y ejecutarlo con `flutter_test`. Semillas válidas mínimas por formato se alteran con truncamiento, bit flip, sustitución, inserción y borrado usando un PRNG local de 32 bits y límites fijos. No se agrega dependencia ni se pone fuzzing en código de producción.

La prueba permite resultados válidos que cumplan invariantes y rechazo mediante errores de formato documentados. Excepciones inesperadas fallan el test; sus entradas se reducen a una regresión mínima antes de corregir el parser. La suite corta en CI conserva una semilla reproducible y deja fuzzing prolongado fuera de este cambio.

## Consecuencias

- Cualquier fallo encontrado es reproducible sin artefactos externos ni random seed de runtime.
- CI gana cobertura sobre fronteras de cuatro parsers con tiempo y memoria acotados.
- Los generadores y el costo de test deben mantenerse explícitos; el smoke fuzz determinista no equivale a cobertura matemática total ni a fuzzing de seguridad continuo.
- No cambian formatos soportados, APIs públicas ni dependencias de producción.
