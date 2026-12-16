# ADR-0325: Alcance y cálculo del gate QA-01 de cobertura

- **Estado:** Propuesto
- **Fecha:** 2026-12-14
- **Contexto:** Issue [#810](https://github.com/Nicolas11Leon/Tunner/issues/810)

## Contexto

El CI fusiona LCOV de cuatro shards y mide 70% sobre todo `lib/`, mientras QA-01 exige al menos 90% en `lib/core/` y `lib/features/`. La línea base ejecutada en `qa` es 65.104/77.770 líneas (83,71%) en esos dos árboles. Un gate con alcance diferente no es evidencia de cumplimiento y un umbral actualizado antes de cubrir la brecha bloquearía la rama.

## Decisión

Definir el objetivo QA-01 como cobertura combinada por líneas de `core/` y `features/`, calculada después de unir shards por ruta y línea. El reporte también expone ambos árboles por separado. Añadir pruebas de comportamiento para cubrir el déficit medido y habilitar el umbral del 90% en el mismo cambio que lo alcanza. El cálculo no excluye archivos para mejorar artificialmente el porcentaje y no agrega dependencias.

## Consecuencias

- El gate representa directamente el criterio del issue y su denominador es auditable.
- Los porcentajes por árbol permiten detectar desequilibrios escondidos por el combinado.
- Las pruebas adicionales elevan el costo de CI; se conserva el paralelismo existente por shards.
- Cambios futuros en el denominador deben aparecer en el reporte y conservar la cobertura sin introducir exclusiones oportunistas.

## Alternativas Consideradas

1. **Elevar el gate general de `lib/` a 90% sin filtrar alcance:** descartada porque mide módulos fuera del issue y no presenta ambos árboles.
2. **Reducir el denominador mediante exclusiones:** descartada porque falsea la cobertura real y hace la métrica menos útil.
3. **Aplicar el 90% inmediatamente:** descartada porque la línea base está 6,29 puntos por debajo y dejaría `qa` sin posibilidad de integrar.
