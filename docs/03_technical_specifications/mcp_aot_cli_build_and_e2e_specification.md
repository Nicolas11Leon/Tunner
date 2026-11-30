# Especificacion Tecnica: Compilacion AOT del Servidor MCP, Identidad de Build y Validacion E2E / Integration Test

## Metadatos del Documento

- **ID del Documento:** `DOC-MCP-2026-005`
- **Titulo Oficial:** `Compilacion Nativa AOT del Servidor MCP, Trazabilidad de buildHash y Pruebas E2E / Integration Test`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-11-29`
- **Ultima Modificacion:** `2026-11-29`
- **Fase Asociada:** `Fase P0 (Red de Seguridad - A2-US-0.5 / Issue #303)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el mecanismo oficial para compilar el servidor MCP de Tunner (`bin/tunner_mcp_server.dart`) en un ejecutable nativo Ahead-Of-Time (AOT), exponer el identificador criptografico de compilacion (`buildHash`) durante el handshake JSON-RPC `initialize`, y validar tanto el binario compilado mediante pruebas End-to-End fuera de proceso (`Process.start`) como la suite `integration_test/` en escritorio Linux sin monitor fisico (`xvfb-run`).

---

## 2. Contexto del Problema y Justificacion Tecnica

### 2.1 Planteamiento del Problema
En `DOC-AUDIT-2026-002` (`MCP-28`, `MCP-29`, `TEST-05`) se detectaron tres brechas de aseguramiento:
1. Las pruebas existentes de MCP ejecutaban `McpDispatcher` en memoria dentro del test runner sin validar el binario nativo AOT real compilado ni su ciclo de vida sobre `stdin`/`stdout`.
2. El objeto `serverInfo` retornado por `initialize` omitia el hash de compilacion (`buildHash`), impidiendo verificar en tiempo de ejecucion que version exacta del servidor esta corriendo un cliente LLM.
3. La suite `integration_test/` no tenia validacion continua en escritorio Linux y presentaba inconsistencias de inicializacion de `IntegrationTestWidgetsFlutterBinding` y aislamiento de plugins nativos al ejecutarse en lote.

### 2.2 Decision de Toolchain en Dart SDK 3.11.5
Al evaluar las herramientas de compilacion AOT sobre Dart SDK `3.11.5`:
- `dart compile exe` rechaza la compilacion en proyectos cuyo `pubspec.lock` contenga paquetes con build hooks activos (por ejemplo, `objective_c` como dependencia transitiva de plugins Flutter), emitiendo el error: `'dart compile' does not support build hooks, use 'dart build' instead`.
- `dart build cli --target=bin/tunner_mcp_server.dart -o build/mcp_cli` ejecuta los build/link hooks de forma estable y genera un bundle AOT autocontenido en `build/mcp_cli/bundle/bin/tunner_mcp_server` (`tunner_mcp_server.exe` en Windows).
- Dado que `dart build cli` en Dart `3.11.5` no acepta opciones `-D`, el sistema soporta ambos mecanismos de forma compatible: prioridad para `String.fromEnvironment('TUNNER_BUILD_HASH')` y respaldo mediante `McpBuildInfo.defaultBuildHash`, estampado atomicamente por `scripts/build_mcp_cli.sh` / `scripts/build_mcp_cli.ps1` y restaurado al salir mediante manejadores `trap` / `try-finally`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos
- **REQ-01 (`MCP-29`):** El metodo JSON-RPC `initialize` debe retornar en `result.serverInfo` los campos `name`, `version` y `buildHash` (cadena no vacia; hash corto de Git en binarios compilados por script o `dev-local` en ejecuciones sin estampado).
- **REQ-02 (`MCP-28`):** Los scripts `scripts/build_mcp_cli.sh` (POSIX) y `scripts/build_mcp_cli.ps1` (Windows) deben compilar `bin/tunner_mcp_server.dart` mediante `dart build cli` generando `build/mcp_cli/bundle/bin/tunner_mcp_server(.exe)` sin dejar modificaciones sucias en el repositorio Git.
- **REQ-03 (`MCP-28`):** La prueba `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart` debe lanzar el binario AOT real con `Process.start`, ejecutar `initialize`, `notifications/initialized`, `tools/list`, `tools/call` (`tunner_server_health` y operaciones reales confinadas en workspace temporal), verificar cierre limpio al cerrar `stdin` y confirmar salida `!= 0` ante `--workspace=/`.
- **REQ-04 (`TEST-05`):** Todos los archivos en `integration_test/` deben inicializar `IntegrationTestWidgetsFlutterBinding.ensureInitialized()` cuando se ejecuten en dispositivo `-d linux` y operar de forma determinista y aislada de hardware/directorios del usuario.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Protocolo MCP (`lib/mcp/protocol/` y `bin/`)
- `McpBuildInfo` (`lib/mcp/protocol/mcp_build_info.dart`): encapsula `String.fromEnvironment('TUNNER_BUILD_HASH')` y `defaultBuildHash`.
- `McpDispatcher` (`lib/mcp/protocol/mcp_dispatcher.dart`): recibe `buildHash` opcional (por defecto `McpBuildInfo.buildHash`) y lo expone en `_handleInitialize`.
- `bin/tunner_mcp_server.dart`: instancia `McpDispatcher` con `buildHash: McpBuildInfo.buildHash` y registra dicho hash en la linea de diagnostico inicial por `stderr`.

### 4.2 Scripts de Empaquetado AOT (`scripts/`)
- `scripts/build_mcp_cli.sh` y `scripts/build_mcp_cli.ps1`: resuelven el hash (`TUNNER_BUILD_HASH` o `git rev-parse --short HEAD`), resguardan y actualizan `lib/mcp/protocol/mcp_build_info.dart`, ejecutan `dart build cli`, registran `build/mcp_cli/BUILD_HASH` y restauran el archivo fuente original en bloque de limpieza garantizado.

---

## 5. Criterios de Rendimiento y Validacion

- **Latencia de arranque AOT:** arranque sub-segundo del proceso MCP nativo sin sobrecarga JIT.
- **Cero Busy-Waiting:** el transporte `stdio` permanece suspendido por streams asincronos y finaliza limpiamente al recibir EOF en `stdin`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Pruebas unitarias y de protocolo MCP (`flutter test --no-pub test/mcp/`).
- [ ] Prueba E2E fuera de proceso contra binario AOT compilado (`mcp_aot_binary_process_e2e_test.dart`).
- [ ] Suite completa `integration_test/` en `-d linux` bajo `xvfb-run`.
- [ ] Analisis estatico limpio (`flutter analyze --no-fatal-infos`).
