# PLAN-GLOBAL-QA01-2026-04

- **Título:** Cubrir rutas de los handlers MCP del Modular Rack
- **Fase:** Global
- **Estado:** En progreso
- **ADR relacionado:** N/A; no cambia arquitectura ni contratos.
- **Documento base:** [Especificación DOC-QA-2026-04](../03_technical_specifications/qa01_modular_rack_mcp_handlers_coverage_04.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Agregar pruebas observables para las ramas no cubiertas de `modular_rack_handlers.dart`, actualmente en 82/184 líneas cubiertas (44,57%) según LCOV de CI #1512.

### 1.2 Límites

- **Incluido:** herramientas MCP de ciclo de vida, conexiones, señales y persistencia de topología.
- **Excluido:** cambios en código de producto, formato del protocolo, contrato de SignalBus o gate global de cobertura.

## 2. Dependencias y tecnologías

- Flutter/Dart del lockfile del proyecto y `flutter_test` existente.
- Sin dependencias nuevas, servicios, audio físico ni código nativo.

## 3. Plan paso a paso

1. [x] Crear un fixture headless aislado con `TunnerHeadlessFacade`, registro MCP y directorio temporal.
2. [x] Cubrir errores y resultados de ciclo de vida de módulos y conexiones.
3. [x] Cubrir inyección de los cinco tipos de evento, defaults, broadcast y tipo desconocido.
4. [x] Cubrir exportación a JSON inline/archivo y restauración válida, ausente, malformada y raíz no objeto.
5. [x] Ejecutar suite focal más regresión `mcp_studio_modules_test.dart`: 11 pruebas pasan; `flutter analyze --no-pub` y `git diff --check` limpios. Cobertura focal 82/184 → 163/184 (+81).
6. [x] CI #1517 midió `core/` 16.668/18.608 (89,5744%), `features/` 56.697/64.276 (88,2087%) y combinado 73.365/82.884 (88,5153%). El handler quedó en 163/184 (88,59%); #810 sigue abierto, faltan 1.231 líneas al denominador actual.
7. [ ] Seleccionar la siguiente tranche desde el LCOV consolidado; cerrar #810 solo al alcanzar 90%.

## 4. Estrategia de rollback

Revertir únicamente los tests y esta documentación si la suite es no determinista o si el harness temporal afecta otros tests. No se cambia producción.

## 5. Criterios de aceptación

- [ ] Casos normales y alternativos verifican resultados públicos/códigos MCP.
- [ ] Suite focal y regresión MCP pasan; analyzer y formato limpios.
- [ ] Ningún archivo fuente supera 700 LOC; no se modifica `lib/`.
- [ ] CI completa verde y LCOV consolidado documentado antes de integrar.
- [ ] El issue #810 permanece abierto mientras falte el objetivo del 90%.
