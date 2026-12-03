# Architecture Decision Record (ADR) 0269: Atomización de God Classes Restantes (ARCH-10)

- **Estado:** Aprobado
- **Fecha:** 2026-12-03
- **Fase:** Fase 8 (`A2-US-8.4` / `#377`)
- **Relacionado:** `DOC-ARCH-2026-84`, `PLAN-F8-ARCH10-2026-084`, `UC-254`

---

## 1. Contexto y Problema
La auditoría `ARCH-10` (`#377`) identificó 5 archivos de shell/workspace/DJ (`main_app_shell.dart`, `composition_notation_workspace_view.dart`, `studio_desktop_app_shell.dart`, `dj_console_view_model.dart`, `dj_studio_workstation_view.dart`) y todos los módulos MCP en `lib/mcp/modules/` por encima del umbral saludable de 700 LOC (alcanzando hasta 3,858 LOC en `notation_editor_mcp_module.dart`).

## 2. Decisión Arquitectónica
1. **Umbral estricto de `<= 700` LOC** verificado automáticamente por `test/core/architecture/a2_us_8_4_god_classes_loc_test.dart` sobre todos los archivos objetivo, sus submódulos extraídos y todo `lib/mcp/modules/**/*.dart`.
2. **Patrón Fachada + Submódulos para MCP:** Cada `*_mcp_module.dart` se mantiene como fachada (`<= 300` LOC) delegando el registro de herramientas a archivos cohesivos por caso de uso dentro de `lib/mcp/modules/<module>/`. Se preservan al 100% los nombres de herramientas, parámetros y respuestas.
3. **Patrón Composición + Delegación para UI y ViewModels:** Los shells, workspaces y vistas DJ extraen sub-widgets a `widgets/` y lógica/estado cohesivo a `controllers/` o `part` dedicados, preservando todas las firmas públicas y `Key(...)` usadas en pruebas.
4. **Exenciones explícitas:** `tuner_viewmodel.dart` (cubierto por `#277` US-10) y archivos `*painter*.dart` quedan fuera de este alcance según `#377`.

## 3. Consecuencias
- **Positivas:** Reducción drástica de complejidad cognitiva, cumplimiento verificable en CI mediante test de arquitectura, menor riesgo de conflictos de merge y preservación total de contratos públicos.
- **Negativas:** Incremento controlado en el número de archivos pequeños y cohesivos en `lib/mcp/modules/` y en los directorios `widgets/`/`controllers/` de las features afectadas.
