# Plan de Implementación (PLAN-A2-US-6.4): Validación Estricta sin Fallbacks Silenciosos

- **ID del Plan:** `PLAN-A2-US-6.4`
- **Título Oficial:** Implementación de Validación Estricta y Pruebas en Herramientas MCP de Notación (`MCP-05`, `TH-49`, `TH-17`)
- **Estado:** `En Ejecución`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría P6

---

## 1. Objetivos del Plan
1. Redactar el test unitario y de integración `test/mcp/a2_us_6_4_strict_validation_test.dart` reproduciendo los defectos de fallbacks silenciosos (`"XYZ"` -> `C4`, `C9` -> `C8`, `Fx4` -> `F4`, duración truncada, desbordes recortados, BPM `999` -> `300`).
2. Actualizar `NotationEditorMcpModule` y clases de dominio asociadas para incorporar validación estricta y rechazo con `isError: true`.
3. Validar mediante `flutter test` y `flutter analyze --no-pub`.
4. Documentar conforme a estándares del proyecto.

---

## 2. Fases de Ejecución
- **Fase 1:** Creación de especificaciones, casos de uso y ADRs.
- **Fase 2:** Implementación del archivo de prueba `test/mcp/a2_us_6_4_strict_validation_test.dart`.
- **Fase 3:** Refactorización de la validación estricta en el módulo MCP y componentes de notación.
- **Fase 4:** Verificación y pruebas finales con `flutter test` y `flutter analyze --no-pub`.
