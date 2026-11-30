# Plan de Implementacion — A2-US-0.5: Compilacion AOT del Servidor MCP, Hash de Build y Validacion E2E / Integration Test

## Metadatos del Plan

- **ID del Plan:** `PLAN-P0-MCP-2026-005`
- **Titulo de la Implementacion:** `Compilacion AOT CLI del servidor MCP, exposicion de buildHash en serverInfo, E2E fuera de proceso y verificacion de integration_test`
- **Fase del Proyecto:** `Fase P0 (Red de Seguridad - Auditoria v2)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0212](../04_adrs/0212_mcp_workspace_path_guard_and_atomic_write_security.md)
- **Documento Funcional Base:** [MCP AOT CLI Build & E2E Specification](../03_technical_specifications/mcp_aot_cli_build_and_e2e_specification.md) y [PLAN-GLOBAL-AUDIT2-2026-001](plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario

Garantizar que el servidor MCP nativo (`bin/tunner_mcp_server.dart`) compile de forma reproducible a un binario ejecutable nativo AOT multiplataforma, exponga su identificador de compilacion (`buildHash`) en `initialize -> serverInfo`, y sea validado mediante una prueba End-to-End real fuera de proceso (`Process.start`) comunicada exclusivamente por `stdin`/`stdout` JSON-RPC 2.0. Adicionalmente, asegurar la ejecucion completa y determinista de `integration_test/` en escritorio Linux bajo `xvfb-run` (`TEST-05`).

### 1.2 Limites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):**
  - `lib/mcp/protocol/mcp_build_info.dart` y `lib/mcp/protocol/mcp_dispatcher.dart`: soporte de `buildHash` en `serverInfo` via `String.fromEnvironment('TUNNER_BUILD_HASH')` con respaldo estampable en build (`MCP-29`).
  - `bin/tunner_mcp_server.dart`: inyeccion y registro de `buildHash` en `McpDispatcher` y log de arranque por `stderr`.
  - `scripts/build_mcp_cli.sh` y `scripts/build_mcp_cli.ps1`: scripts de compilacion AOT CLI reproducibles para Linux/macOS y Windows usando `dart build cli` (`MCP-28`).
  - `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart`: prueba E2E real fuera de proceso con `Process.start`, protocolo JSON-RPC 2.0 completo, confinamiento de workspace y validacion de codigo de salida no-cero con `--workspace=/`.
  - `integration_test/`: ajuste de aislamiento (`IntegrationTestWidgetsFlutterBinding`, `disablePlatformPlugins`, `workspaceRootOverride`) para que `flutter test integration_test -d linux` pase al 100 % bajo `xvfb-run` (`TEST-05`).
- **Excluido (Out-of-Scope):**
  - Modificacion de `.github/workflows/ci.yml` (coordinado por separado para evitar conflictos con `PR #388`).
  - Creacion de `hook/build.dart` personalizado en el paquete raiz (reservado para Fase P4).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `3.11.5` (estable).
  - Flutter SDK: `3.41.x` (estable).
  - Hallazgo tecnico de SDK: en Dart `3.11.5`, `dart compile exe` falla con `'dart compile' does not support build hooks, use 'dart build' instead` debido a dependencias transitivas con build hooks en `pubspec.lock` (como `objective_c`). El comando estable soportado por el SDK es `dart build cli --target=bin/tunner_mcp_server.dart -o build/mcp_cli`, el cual genera el bundle nativo AOT en `build/mcp_cli/bundle/bin/tunner_mcp_server` (`.exe` en Windows). Dado que `dart build cli` aun no expone el flag `-D` en `3.11.5`, los scripts de build estampan de forma atomica `McpBuildInfo.defaultBuildHash` (restaurandolo mediante `trap` / `finally` al finalizar) mientras preservan `String.fromEnvironment('TUNNER_BUILD_HASH')` como prioridad.
- **Riesgo Tecnologico:**
  - No introduce dependencias externas nuevas ni afecta el bucle principal de Flutter.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Protocolo MCP (`MCP-29`)
- [ ] Crear `lib/mcp/protocol/mcp_build_info.dart` con resolucion `String.fromEnvironment('TUNNER_BUILD_HASH')` y fallback `defaultBuildHash`.
- [ ] Actualizar `McpDispatcher` para incluir `buildHash` dentro de `serverInfo` en `_handleInitialize`.
- [ ] Actualizar `bin/tunner_mcp_server.dart` para pasar y registrar `buildHash`.

### Paso 2: Scripts de Compilacion AOT CLI (`MCP-28`)
- [ ] Crear `scripts/build_mcp_cli.sh` (Linux/macOS) y `scripts/build_mcp_cli.ps1` (Windows) con `dart build cli`, estampado atomico de `TUNNER_BUILD_HASH` (`git rev-parse --short HEAD`) y restauracion limpia del arbol fuente.

### Paso 3: E2E Real Fuera de Proceso y `integration_test/` (`MCP-28`, `TEST-05`)
- [ ] Crear `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart` cubriendo compilacion/localizacion, `initialize`, `notifications/initialized`, `tools/list`, `tools/call` (`tunner_server_health`, `tunner_fs_write_file`, `tunner_fs_read_file`), cierre limpio de `stdin` y rechazo de `--workspace=/`.
- [ ] Ajustar `integration_test/` para inicializacion consistente de `IntegrationTestWidgetsFlutterBinding` y aislamiento en `app_boot_integration_test.dart`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format` sobre los archivos modificados.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test --no-pub test/mcp/`.
- [ ] Ejecutar `xvfb-run -a flutter test integration_test -d linux --no-pub`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** `3c865f8` (`origin/qa`).
- **Mitigacion Inmediata:** Reversion atomica del commit en la rama `audit2/p0/us-0-5-e2e-real-del-servidor-mcp-y` sin impacto en `qa`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] `serverInfo` expone `name`, `version` y `buildHash` no vacio conforme a MCP `2024-11-05`.
- [ ] `scripts/build_mcp_cli.sh` y `scripts/build_mcp_cli.ps1` compilan `bin/tunner_mcp_server.dart` a ejecutable AOT sin dejar cambios sucios en Git.
- [ ] `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart` pasa al 100 % comunicando por `stdin`/`stdout` reales con `Process.start`.
- [ ] `integration_test/` pasa al 100 % con `flutter test integration_test -d linux --no-pub` bajo `xvfb-run`.
- [ ] `flutter analyze --no-fatal-infos` y `flutter test --no-pub test/mcp/` en verde sin emojis en codigo ni documentacion.
