# Especificación Técnica: Atomización de God Classes Restantes (ARCH-10)

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-84`
- **Título Oficial:** Atomización de God Classes Restantes en Shells, Workspaces, DJ Console y Módulos MCP
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Última Modificación:** 2026-12-03
- **Fase Asociada:** Fase 8 (Audit 2 - `A2-US-8.4` / `#377`)
- **Autor / Revisor Principal:** Tunner Architecture Team

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define la descomposición modular de las *god classes* restantes identificadas en la auditoría `ARCH-10` (`#377`): los shells de aplicación (`main_app_shell.dart`, `studio_desktop_app_shell.dart`), el workspace de notación (`composition_notation_workspace_view.dart`), los componentes de consola DJ (`dj_console_view_model.dart`, `dj_studio_workstation_view.dart`) y todos los módulos MCP en `lib/mcp/modules/` que superan las 700 líneas de código (LOC).

El objetivo técnico es reducir cada archivo fuente y clase objetivo a `<= 700` LOC mediante composición, delegación y extracción de submódulos cohesivos por caso de uso, manteniendo intactas al 100% las APIs públicas, las `Key(...)` de widgets usadas en pruebas y los nombres y contratos de todas las herramientas MCP.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Diversos archivos de presentación, estado y registro MCP habían crecido entre 703 y 3,858 LOC, concentrando múltiples responsabilidades (construcción de toolbars, paneles laterales, manejo de estado de transporte, enrutamiento de comandos y decenas de handlers MCP) en un único archivo. Esto dificulta la mantenibilidad, incrementa el acoplamiento accidental y degrada la velocidad de revisión y pruebas.

### 2.2 Fundamento Arquitectónico
Siguiendo Clean Architecture y el principio de Responsabilidad Única (SRP) dentro del monolito modular de Tunner:
- **Fachada + Submódulos (Módulos MCP):** El archivo raíz `*_mcp_module.dart` conserva la firma pública (`register(McpServer server, ...)` o equivalente) y delega el registro por dominio funcional a submódulos en `lib/mcp/modules/<module>/`.
- **Composición UI y Delegados de Estado (Shells / Workspaces / DJ):** Las vistas y ViewModels delegan sub-árboles de UI a widgets dedicados en `widgets/` y bloques lógicos coherentes a controladores/delegados en `controllers/` o `delegates/`, o mediante `part` / mixins cohesivos cuando comparten estado privado de `State<T>` o `ChangeNotifier`.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Ningún archivo objetivo (`main_app_shell.dart`, `composition_notation_workspace_view.dart`, `studio_desktop_app_shell.dart`, `dj_console_view_model.dart`, `dj_studio_workstation_view.dart`) ni ningún archivo bajo `lib/mcp/modules/` puede superar las `700` LOC.
- **REQ-02:** Cada archivo extraído en `widgets/`, `controllers/`, `delegates/` o `lib/mcp/modules/<module>/` debe mantenerse en `<= 700` LOC.
- **REQ-03:** Cero cambios en nombres de herramientas MCP, esquemas de entrada/salida, rutas de navegación, APIs públicas de clases o `Key(...)` de widgets.
- **REQ-04:** Cero duplicación de lógica: helpers comunes se centralizan en utilidades locales del módulo.

### 3.2 Casos de Borde y Condiciones de Error
- **Estado privado de Flutter (`State<T>`):** Los métodos auxiliares que invocan `setState` o acceden a campos privados del `State` pueden modularizarse usando archivos `part` o pasando callbacks explícitos a sub-widgets sin romper el ciclo de vida de `Ticker`/`AnimationController`.
- **Notificaciones de `ChangeNotifier`:** En `DjConsoleViewModel`, los delegados deben notificar cambios de forma determinista mediante un callback `notifyListeners` inyectado o `part` cohesivos, evitando fugas de memoria al hacer `dispose()`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Módulos MCP (`lib/mcp/modules/`)
Cada módulo MCP > 700 LOC se refactoriza en:
- `lib/mcp/modules/<module>_mcp_module.dart` (fachada `<= 300` LOC).
- `lib/mcp/modules/<module>/<submodulo>.dart` (registradores/handlers cohesivos `<= 700` LOC cada uno).

### 4.2 Shells, Workspaces y DJ Console
- `lib/core/design_system/organisms/studio_desktop_app_shell.dart` -> extracción de paneles/barras en `lib/core/design_system/organisms/studio_desktop_shell/`.
- `lib/features/navigation/presentation/main_app_shell.dart` -> extracción de controladores/widgets en `lib/features/navigation/presentation/widgets/` y `controllers/`.
- `lib/features/workspaces/presentation/composition_notation_workspace_view.dart` -> extracción en `lib/features/workspaces/presentation/widgets/` y `controllers/`.
- `lib/features/dj_console/presentation/dj_console_view_model.dart` -> extracción de delegados/partes en `lib/features/dj_console/presentation/controllers/` o `delegates/`.
- `lib/features/dj_console/presentation/dj_studio_workstation_view.dart` -> extracción de sub-widgets en `lib/features/dj_console/presentation/widgets/`.

---

## 5. Criterios de Rendimiento y Benchmarking

- Sin impacto negativo en latencia de audio ni FPS de renderizado: la atomización es puramente estructural en tiempo de compilación/composición y no añade capas de red ni isolates adicionales.
- Análisis estático (`flutter analyze --no-pub`) limpio: `0` errores, `0` warnings, `0` lints.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Test automatizado `test/core/architecture/a2_us_8_4_god_classes_loc_test.dart` validando `<= 700` LOC en todos los archivos objetivo y extraídos.
- [x] `flutter analyze --no-pub` con `No issues found!`.
- [x] `flutter test --no-pub test/core/architecture/ test/mcp/ test/features/navigation/ test/features/workspaces/ test/features/dj_console/` pasando al 100% (454/454 pruebas).

---

## 7. Referencias Técnicas y Bibliografía

1. `AGENTS.md` — Constitución del proyecto Tunner y reglas `ARCH-10`.
2. `docs/04_adrs/0269_god_classes_atomization_arch10.md`.
3. `docs/02_use_cases/254_uc_god_classes_atomization.md`.
