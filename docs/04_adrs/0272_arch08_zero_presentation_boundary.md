# ADR-0272: mantener cero excepciones de presentación a adaptadores

- **Estado:** Accepted
- **Fecha:** 2026-12-13
- **Dominio:** Arquitectura / Clean Architecture

## Contexto
ARCH-08 busca eliminar las dependencias directas de la capa de presentación hacia `data/` e `infrastructure/`. En la línea base actual no hay imports de ese tipo ni excepciones de presentación en la allowlist. La comprobación previa solo bloqueaba violaciones no registradas, por lo que una entrada de deuda nueva podría silenciar una regresión.

## Decisión
Conservar el analyzer ARCH-07 y reforzar el test para exigir el conjunto completo de violaciones presentationBoundary vacío y prohibir entradas de esa regla en la allowlist. La infraestructura concreta se construye en el composition root y se inyecta a través de contratos.

## Consecuencias
- **Positivas:** hace verificable la deuda cero y evita ocultar regresiones con excepciones.
- **Negativas:** un refactor futuro que intente añadir una excepción temporal tendrá que resolverse antes de integrarse.
- **Riesgos:** un test gate puede ser eludido si se elimina; CODEOWNERS/revisión siguen siendo controles complementarios.

## Validación
La prueba ARCH-07 ejecuta 13 casos y confirma cero imports, cero excepciones permitidas y cero SCC nuevos. El análisis estático del proyecto pasa.
