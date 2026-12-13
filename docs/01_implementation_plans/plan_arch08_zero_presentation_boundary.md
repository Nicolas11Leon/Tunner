# Plan ARCH-08: cero excepciones en el límite de presentación

- **ID del Plan:** PLAN-FASE1-ARCH-2026-629
- **Fase del Proyecto:** Fase 1
- **Estado:** Completado (verificaciones locales; CI pendiente)
- **ADR Relacionado:** [ADR-0272](../04_adrs/0272_arch08_zero_presentation_boundary.md)
- **Documento Funcional Base:** [DOC-ARCH-08](../03_technical_specifications/arch08_zero_presentation_boundary.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Formalizar y proteger el estado actual en que `presentation/` no importa directamente `data/` ni `infrastructure/`, impidiendo que se aprueben excepciones mediante allowlist.

### 1.2 Límites del alcance
- **Incluido:** reforzar la prueba ARCH-07, afirmar que no existen violaciones ni allowlist para `presentationBoundary`, documentar la decisión y el flujo de verificación.
- **Excluido:** refactorizar imports de producción; la línea base actual ya no contiene violaciones de esa regla.

## 2. Dependencias y tecnología
- Dart y Flutter existentes; no se añaden paquetes.
- Cambio limitado a prueba de arquitectura y documentación; sin código de producción, FFI ni impacto de rendimiento de ejecución.

## 3. Pasos
1. Confirmar la línea base con la prueba del import graph y un inventario de imports de presentación.
2. Añadir una aserción absoluta de cero violaciones `presentationBoundary` y cero entradas de esa regla en la allowlist.
3. Ejecutar la prueba ARCH-07, análisis estático y verificaciones de formato/diff.

## 4. Rollback
- **Punto de restauración:** commit base de `qa` `3eaa4c76b0eb3d0d8ef43c4a9f839862cc59bc9c`.
- **Mitigación:** revertir el commit del PR; la implementación de producción no cambia.

## 5. Criterios de aceptación
- [ ] Ningún archivo en `lib/**/presentation/` importa `data/` o `infrastructure/`.
- [ ] La suite falla si se incorpora una excepción de presentación a la allowlist.
- [ ] ARCH-07/Tarjan, `flutter analyze --no-pub` y formato pasan.
- [ ] PR independiente hacia `qa` cierra #629.

## 6. Estado y resultados
La prueba ARCH-07 pasa con 13 casos; la verificación absoluta confirma cero imports presentation-to-data/infrastructure y cero excepciones de presentación en allowlist. Tarjan no detecta SCC nuevos. `flutter analyze --no-pub` no reporta problemas. `dart format` y `git diff --check` pasan. CI remoto pendiente.
