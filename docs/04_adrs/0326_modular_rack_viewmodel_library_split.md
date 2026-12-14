# ADR-0326: Extracción del ModularRackViewModel a unidades Dart del mismo library

- **Estado:** Propuesto
- **Fecha:** 2026-12-14
- **Fase:** Global
- **Contexto:** Issue [#810](https://github.com/Nicolas11Leon/Tunner/issues/810), PR [#928](https://github.com/Nicolas11Leon/Tunner/pull/928)

## Contexto

El CI rechazó la PR #928 en `Enforce 700 LOC limit on changed source files`: `lib/features/modular_rack/presentation/modular_rack_viewmodel.dart` contiene 1.495 líneas. Al fallar ese paso, formato, análisis estático y fusión/umbral de cobertura se omitieron. El archivo concentra estado y ciclo de vida del rack, despacho de señales y persistencia de proyectos. La restricción de 700 LOC también está en `AGENTS.md` y en el plan QA-01.

## Decisión

Separar la implementación en archivos `part` del mismo library Dart, agrupados por señales, gestión de módulos y controles/persistencia de proyectos. Mantener `ModularRackViewModel`, `StandardRackNode`, sus miembros privados, los imports públicos existentes y el orden de ejecución en la unidad principal. No cambiar lógica, firmas, dependencias ni el contrato externo. Cada archivo fuente resultante tendrá menos de 700 LOC.

## Consecuencias

- El límite del CI vuelve a ser alcanzable y habilita los pasos de análisis y cobertura que se saltaron.
- La privacidad de Dart se conserva dentro del library y la clase pública mantiene su importación actual.
- La estructura queda más fácil de navegar por responsabilidad, pero requiere conservar las directivas `part` y `part of` al añadir nuevos métodos.
- La prueba arquitectónica `ARCH-2` mantiene una allowlist explícita para estas cuatro unidades y continúa rechazando cualquier directiva sin revisar.
- El cambio se verifica con análisis estático, tests del rack y suite completa; cualquier diferencia funcional invalida la extracción.

## Alternativas Consideradas

1. **Relajar o excluir el límite de LOC:** descartada porque contradice una regla existente del proyecto y deja sin resolver un archivo de 1.495 líneas.
2. **Mover lógica a extensiones en libraries separadas:** descartada porque los miembros privados del ViewModel y los nodos requieren acceso de biblioteca.
3. **Dividir en `part` files del mismo library:** seleccionada porque separa responsabilidades y conserva privacidad y API sin introducir dependencias.
