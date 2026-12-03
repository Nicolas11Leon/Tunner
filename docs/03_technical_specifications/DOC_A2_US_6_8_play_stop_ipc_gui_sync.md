# DOC-A2-US-6.8: Reproducción Real (`tunner_play` / `tunner_stop`) y Sincronización IPC Autenticada con GUI

## Metadatos del Documento

- **ID del Documento:** `DOC-MCP-2026-608`
- **Título Oficial:** `Especificación Técnica de Reproducción Real (tunner_play/tunner_stop) y Puente IPC Autenticado con ScoreSession`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Fase 6 (Auditoría 2 - MCP & Studio Sync)`
- **Autor / Revisor Principal:** `Tunner Core Engineering`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación resuelve la brecha crítica de desconexión entre el servidor MCP de Tunner y el motor real de reproducción/GUI del estudio (`A2-US-6.8 / MCP-26`). Hasta ahora, el servidor MCP carecía de herramientas `tunner_play` / `tunner_stop` conectadas al secuenciador real `ScorePlaybackCoordinator`, y el puente loopback `TunnerIpcBridge` carecía de autenticación, bidireccionalidad y consumidor integrado en la capa de presentación (`StudioCompositionRoot` / `TunerViewModel`).

Con esta implementación, las herramientas `tunner_play`, `tunner_stop` y `tunner_playback_status` (además del recurso `tunner://playback/status`) operan directamente sobre el `ScorePlaybackCoordinator` real, mientras `TunnerIpcBridge` incorpora handshake autenticado por token compartido en `127.0.0.1` y sincronización bidireccional en vivo de `ScoreSession` y estado de transporte entre el servidor MCP y la GUI.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
1. **Ausencia de transporte MCP sobre partitura:** `NotationEditorMcpModule` exponía edición y exportación, pero no contaba con `tunner_play` ni `tunner_stop` conectados a `ScorePlaybackCoordinator`.
2. **IPC sin autenticación ni consumidor GUI:** `TunnerIpcBridge` aceptaba cualquier conexión local sin verificar identidad ni token compartido, no soportaba tráfico bidireccional servidor → cliente, y `StudioCompositionRoot` / `TunerViewModel` no estaban conectados a `TunnerIpcBridge` ni a `ScoreSession`.
3. **Desincronización Agente ↔ Usuario:** Las mutaciones realizadas por el agente en `TunnerHeadlessFacade.scoreSession` no serializaban el árbol completo de partitura hacia la GUI, ni las ediciones manuales en `TunerViewModel` se propagaban de vuelta al agente.

### 2.2 Fundamento Técnico y Temporal
El secuenciador `ScorePlaybackCoordinator` utiliza resolución PPQ 960 (`legacyTickToPpq960Factor` y `ticksToMs(ticksToScale, tempoMap)`) con reloj monotónico `Stopwatch` y temporizadores compensados (cero *busy-waiting*):
$$\Delta t_{\text{tick}}(\mu\text{s}) = \max\left(t_{\min}, \operatorname{round}\left(\text{ticksToMs}(\text{scale}, \text{TempoMap}) \cdot 1000\right)\right)$$
donde $t_{\min} = 10000\ \mu\text{s}$ para escalas PPQ 960 estándar y el rango de tempo soportado abarca $\text{BPM} \ge 20.0$.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (`tunner_play`):** Debe iniciar `ScorePlaybackCoordinator.startPlayback(score: ..., startMeasure: ..., startSubTick: ...)` sobre la partitura activa (o `scoreId` indicado), aplicar `bpm` si se especifica, emitir `ui.playback.started` por IPC y retornar el estado real (`isPlaying: true`, `bpm`, `measureIndex`, `subTick`). Si no hay partitura activa o `scoreId` no existe, debe fallar explícitamente sin mocks silenciosos.
- **REQ-02 (`tunner_stop`):** Debe detener (`stopPlayback()`) o pausar (`pausePlayback()` cuando `pause: true`) el `ScorePlaybackCoordinator`, emitir `ui.playback.stopped` por IPC y retornar `isPlaying: false`.
- **REQ-03 (`tunner_playback_status` y `tunner://playback/status`):** Debe exponer el estado real en vivo del secuenciador (`isPlaying`, `bpm`, `measureIndex`, `subTick`, `activeScoreId`, `activeScoreTitle`).
- **REQ-04 (Autenticación IPC por Token Compartido):** Cuando `TunnerIpcBridge` inicia servidor con `authToken`, todo cliente entrante debe completar el handshake `ipc.auth` con token coincidente (comparación en tiempo constante) antes de que cualquier evento sea aceptado o difundido. Conexiones no autenticadas o con token inválido son rechazadas y cerradas.
- **REQ-05 (Sincronización Bidireccional de `ScoreSession`):** `ui.score.updated` incluye `score: HierarchicalScore.toMap()`. `TunnerIpcGuiSync` aplica eventos remotos a `ScoreSession` y `TunerViewModel` con supresión de eco (`_isApplyingRemoteEvent`) y propaga ediciones locales de `TunerViewModel` de regreso al servidor MCP.

### 3.2 Casos de Borde y Condiciones de Error
- **Sin partitura activa:** `tunner_play` lanza `McpException.invalidParams` (no inicia timers ni simula éxito).
- **Cliente IPC malicioso o sin handshake:** Rechazado antes de emitir eventos; socket cerrado tras timeout de autenticación (2 s) o primer frame inválido.
- **Desconexión abrupta o modo headless:** `TunnerIpcBridge` degrada limpiamente sin lanzar excepciones no capturadas ni bloquear el servidor MCP.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- `ScoreSession` (`lib/features/sheet_music/domain/score_session.dart`): Fuente única de verdad multi-partitura en Dart puro con pila determinista Undo/Redo.
- `ScorePlaybackCoordinator` (`lib/features/sheet_music/domain/score_playback_coordinator.dart`): Secuenciador real PPQ 960 con `PolyphonicVoicePool`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- `TunnerIpcBridge` (`packages/tunner_mcp/lib/src/ipc/tunner_ipc_bridge.dart`): Transporte loopback `127.0.0.1` bidireccional con framing NDJSON, `generateAuthToken()`, handshake `ipc.auth` / `ipc.auth.ack` / `ipc.auth.error`, comparación en tiempo constante y `broadcastEvent`.
- `TunnerIpcGuiSync` (`lib/mcp/ipc/tunner_ipc_gui_sync.dart`): Coordinador de sincronización en `lib/` que enlaza `TunnerIpcBridge`, `ScoreSession`, `ScorePlaybackCoordinator` y callbacks de aplicación hacia/desde la GUI.
- `TunnerHeadlessFacade` (`lib/mcp/facade/tunner_headless_facade.dart`): Expone `playActiveScore()`, `stopPlayback()`, `getPlaybackStatus()`, `applyRemoteScoreUpdate()` y serializa `score` en `_emitActiveScoreUpdated`.
- `bin/tunner_mcp_server.dart` y `packages/tunner_mcp/bin/tunner_mcp_server.dart`: Aceptan `--ipc-token` / `TUNNER_IPC_TOKEN` y sincronizan eventos entrantes desde la GUI.

### 4.3 Capa de Presentación (Presentation Layer)
- `StudioCompositionRoot` (`lib/app/studio_composition_root.dart`): Posee `ScoreSession`, instancia opcional de servidor `TunnerIpcBridge` + `TunnerIpcGuiSync` (`startIpcServer`), e inyecta la sesión compartida en `TunerViewModel`.
- `TunerViewModel` (`lib/features/tuner/presentation/tuner_viewmodel.dart`): Sincroniza mutaciones de partitura con `ScoreSession` y emite `ui.score.updated`; expone `applyRemoteScore` para reflejar ediciones del agente en vivo en la UI.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** $\le 10\text{ ms}$ en transporte loopback local (`127.0.0.1`) para propagación de eventos de edición y transporte.
- **Consumo de CPU:** Cero *busy-waiting*; lectura asíncrona por eventos de `Socket` y temporización por `Timer` compensado en `ScorePlaybackCoordinator`.
- **Seguridad:** Límite estricto de frame (`defaultMaxFrameBytes = 1 MiB`), timeout de handshake (2 s) y comparación de token en tiempo constante sin filtrar el secreto en logs.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Prueba de reproducción de defecto y verificación integral en `test/mcp/a2_us_6_8_play_stop_ipc_gui_sync_test.dart`.
- [x] Pruebas E2E existentes en `test/mcp/e2e/tunner_mcp_server_e2e_test.dart`.
- [x] Pruebas de módulos de notación en `test/mcp/modules/mcp_notation_modules_test.dart`.
- [x] Análisis estático `flutter analyze --no-pub` y `dart analyze && dart test` en `packages/tunner_mcp`.

---

## 7. Referencias Técnicas y Bibliografía

1. *Proyecto Tunner — `AGENTS.md` (Constitución de Ingeniería y Arquitectura).*
2. *Model Context Protocol (MCP) Specification — Tools, Resources & JSON-RPC 2.0.*
3. *Dart `dart:io` `ServerSocket` / `Socket` & `dart:math` `Random.secure`.*
