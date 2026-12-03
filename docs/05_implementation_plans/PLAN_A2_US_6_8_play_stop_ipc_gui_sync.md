# PLAN-A2-US-6.8: Reproducción Real (`tunner_play` / `tunner_stop`) y Sincronización IPC Autenticada con la GUI

## Metadatos del Plan

- **ID del Plan:** `PLAN-P6-MCP-2026-608`
- **Título de la Implementación:** `tunner_play / tunner_stop sobre ScorePlaybackCoordinator y Puente IPC Autenticado con GUI`
- **Fase del Proyecto:** `Fase 6 (Auditoría 2)`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-0257](../04_adrs/0257_authenticated_ipc_score_session_sync.md)
- **Documento Funcional Base:** [DOC-A2-US-6.8](../03_technical_specifications/DOC_A2_US_6_8_play_stop_ipc_gui_sync.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Conectar las herramientas MCP `tunner_play`, `tunner_stop` y `tunner_playback_status` al secuenciador real `ScorePlaybackCoordinator`, dotar a `TunnerIpcBridge` de autenticación por token compartido y comunicación bidireccional, e integrar el puente con `StudioCompositionRoot`, `TunerViewModel` y `ScoreSession` para que el agente y el usuario compartan en vivo composición y reproducción.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `packages/tunner_mcp/lib/src/ipc/tunner_ipc_bridge.dart` y `packages/tunner_mcp/bin/tunner_mcp_server.dart`.
  - `lib/mcp/ipc/tunner_ipc_bridge.dart` y nuevo coordinador `lib/mcp/ipc/tunner_ipc_gui_sync.dart`.
  - `lib/mcp/facade/tunner_headless_facade.dart` y `lib/mcp/modules/notation_editor_mcp_module.dart`.
  - `bin/tunner_mcp_server.dart`.
  - `lib/app/studio_composition_root.dart` y `lib/features/tuner/presentation/tuner_viewmodel.dart`.
  - Pruebas en `test/mcp/a2_us_6_8_play_stop_ipc_gui_sync_test.dart` y actualización de conteos en `test/mcp/modules/mcp_notation_modules_test.dart`.
- **Excluido (Out-of-Scope):**
  - Modificación de motores FFI nativos en C/C++/Rust o protocolos de red externos (todo permanece en loopback local `127.0.0.1`).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x` (estable).
  - Flutter SDK: estable del proyecto.
  - Paquetes: Solo `dart:io`, `dart:convert`, `dart:math` (`Random.secure()`), `dart:async` y dependencias ya declaradas (`args`, `meta`). No se agregan dependencias externas.
- **Riesgo Tecnológico:**
  - ¿Introduce dependencias nativas o FFI? No.
  - ¿Afecta el rendimiento del bucle principal de Flutter? No; el tráfico IPC es asíncrono por eventos de socket sin *busy-waiting*.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Reproducción del Defecto (Test Previos)
- [ ] Crear `test/mcp/a2_us_6_8_play_stop_ipc_gui_sync_test.dart` verificando:
  1. Existencia y ejecución real de `tunner_play`, `tunner_stop` y `tunner_playback_status` sobre `ScorePlaybackCoordinator`.
  2. Rechazo de conexiones IPC no autenticadas / token inválido y aceptación con token válido.
  3. Sincronización bidireccional de `ScoreSession` y reproducción entre servidor MCP y `TunerViewModel` / `StudioCompositionRoot`.
- [ ] Ejecutar el test para confirmar que reproduce el defecto antes de la corrección.

### Paso 2: Capa de Infraestructura IPC (`packages/tunner_mcp` y `lib/mcp/ipc`)
- [ ] Añadir autenticación por token (`authToken`, `generateAuthToken()`, handshake `ipc.auth` / `ipc.auth.ack`, comparación en tiempo constante) y soporte bidireccional (`broadcastEvent` + decodificación en cliente) en `TunnerIpcBridge`.
- [ ] Crear `TunnerIpcGuiSync` en `lib/mcp/ipc/tunner_ipc_gui_sync.dart` y exportarlo desde `lib/mcp/ipc/tunner_ipc_bridge.dart`.
- [ ] Actualizar `packages/tunner_mcp/bin/tunner_mcp_server.dart` y `bin/tunner_mcp_server.dart` para `--ipc-token` / `TUNNER_IPC_TOKEN` y sincronización entrante desde la GUI.

### Paso 3: Capa de Dominio / Fachada MCP (`TunnerHeadlessFacade` y `NotationEditorMcpModule`)
- [ ] Implementar `playActiveScore`, `stopPlayback`, `getPlaybackStatus`, `applyRemoteScoreUpdate` y serialización de `score` en `_emitActiveScoreUpdated` dentro de `TunnerHeadlessFacade`.
- [ ] Registrar `tunner://playback/status`, `tunner_play`, `tunner_stop` y `tunner_playback_status` en `NotationEditorMcpModule`.

### Paso 4: Capa de Aplicación y Presentación (`StudioCompositionRoot` y `TunerViewModel`)
- [ ] Integrar `ScoreSession` y `startIpcServer` / `TunnerIpcGuiSync` en `StudioCompositionRoot`.
- [ ] Conectar `TunerViewModel` con `ScoreSession` y emisión/recepción de eventos de edición y reproducción en vivo.

### Paso 5: Pruebas, Verificación y Limpieza
- [ ] Ejecutar `dart format` sobre los archivos modificados/creados.
- [ ] Ejecutar `dart analyze && dart test` en `packages/tunner_mcp`.
- [ ] Ejecutar `flutter analyze --no-pub`.
- [ ] Ejecutar `flutter test --no-pub test/mcp/a2_us_6_8_play_stop_ipc_gui_sync_test.dart test/mcp/e2e/tunner_mcp_server_e2e_test.dart test/mcp/modules/mcp_notation_modules_test.dart`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base `ceb16e7` en la rama `audit2/p6/us-6-8-la-app-ejecuta-la-partitura-tunner`.
- **Mitigación Inmediata:** Reversión atómica del commit en el worktree sin afectar el repositorio principal.

---

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md).
- [ ] Cero busy-waiting loops en Isolates y subprocesos.
- [ ] Pruebas unitarias, de integración y E2E pasando al 100% con cero errores de analizador.
- [x] Documentación técnica, caso de uso, ADR y plan redactados en `docs/`.
