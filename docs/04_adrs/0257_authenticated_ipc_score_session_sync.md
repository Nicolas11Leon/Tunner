# ADR-0257: Puente IPC Loopback Autenticado y Sincronización Bidireccional de `ScoreSession`

## Metadatos

- **ID:** `ADR-0257`
- **Estado:** `Accepted`
- **Fecha:** `2026-12-03`
- **Historia Relacionada:** `A2-US-6.8 (#366)` / `MCP-26`

---

## Contexto

El servidor MCP de Tunner (`bin/tunner_mcp_server.dart` y `packages/tunner_mcp/bin/tunner_mcp_server.dart`) se ejecuta como subproceso o en paralelo con la aplicación desktop Flutter (`TunnerApp` / `StudioCompositionRoot` / `TunerViewModel`). Existía un esqueleto `TunnerIpcBridge` sobre `127.0.0.1`, pero presentaba tres deficiencias estructurales:
1. No existía mecanismo de autenticación en el socket loopback, permitiendo que cualquier proceso local inyectara eventos arbitrarios.
2. La comunicación era unidireccional (el cliente MCP solo escribía y descartaba los bytes entrantes; el servidor no difundía eventos hacia clientes).
3. La GUI (`StudioCompositionRoot` / `TunerViewModel`) no instanciaba ni consumía `TunnerIpcBridge` ni compartía `ScoreSession`, dejando el puente como código muerto y sin herramientas `tunner_play` / `tunner_stop` sobre `ScorePlaybackCoordinator`.

---

## Decisión

1. **Autenticación por Token Compartido en Handshake Loopback (`ipc.auth`):**
   - `TunnerIpcBridge` incorpora `authToken` opcional en constructor, `startServer` y `connect`, además de `TunnerIpcBridge.generateAuthToken()` basado en `Random.secure()` (256 bits).
   - Cuando el servidor tiene `authToken` configurado, toda conexión entrante permanece en estado no autenticado hasta enviar `{"event": "ipc.auth", "payload": {"token": "..."}}` dentro de una ventana de 2 segundos. La verificación se realiza en tiempo constante. Los sockets no autenticados o con token inválido son cerrados de inmediato sin emitir eventos al flujo `events`.
   - Se mantiene compatibilidad retroactiva cuando `authToken == null` en pruebas unitarias heredadas que no configuran token.

2. **Transporte IPC Bidireccional:**
   - `TunnerIpcBridge` añade `broadcastEvent(event, payload)` para difusión del servidor hacia clientes autenticados, y habilita el decodificador de frames NDJSON en modo cliente para recibir eventos de la GUI en el mismo `events` stream.

3. **Integración en `StudioCompositionRoot` + `TunerViewModel` + `TunnerHeadlessFacade`:**
   - `TunnerHeadlessFacade` expone `playActiveScore()`, `stopPlayback()`, `getPlaybackStatus()` conectados al `ScorePlaybackCoordinator` real, e incluye el árbol `HierarchicalScore` serializado en `ui.score.updated`.
   - `NotationEditorMcpModule` registra `tunner_play`, `tunner_stop`, `tunner_playback_status` y `tunner://playback/status`.
   - `TunnerIpcGuiSync` (en `lib/mcp/ipc/tunner_ipc_gui_sync.dart`) sincroniza `ScoreSession`, `ScorePlaybackCoordinator` y `TunerViewModel` de forma bidireccional con supresión de bucles de eco.

---

## Consecuencias

### Positivas
- El agente MCP puede iniciar y detener reproducción real en `ScorePlaybackCoordinator` tanto en modo headless como sincronizado con el estudio GUI.
- El usuario visualiza y edita en vivo la misma partitura que compone el agente, y sus ediciones regresan al agente en tiempo real.
- El canal loopback queda protegido contra inyección no autorizada mediante token efímero de 256 bits.

### Negativas / Trade-offs
- El proceso MCP requiere recibir `--ipc-port` y `--ipc-token` (o `TUNNER_IPC_TOKEN`) cuando se acopla a una instancia GUI autenticada.
- La serialización completa de `HierarchicalScore` en `ui.score.updated` asume partituras dentro del límite de 1 MiB por frame NDJSON (`defaultMaxFrameBytes`).
