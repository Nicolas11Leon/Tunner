# UC-242: Reproducción de Partitura (`tunner_play` / `tunner_stop`) y Sincronización IPC Autenticada con la GUI

## Metadatos

- **ID:** `UC-242`
- **Historia Relacionada:** `A2-US-6.8 (#366)` / `MCP-26`
- **Actor Principal:** Agente MCP / Compositor IA, Usuario en Tunner Studio GUI
- **Actores Secundarios:** `TunnerHeadlessFacade`, `ScorePlaybackCoordinator`, `TunnerIpcBridge`, `StudioCompositionRoot`, `TunerViewModel`
- **Estado:** `Approved`

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart LR
    Agent["Agente MCP (Cliente)"]
    User["Usuario (Tunner Studio GUI)"]

    subgraph TunnerSystem["Ecosistema Tunner (MCP + GUI)"]
        UC1(["UC-242.1: Handshake IPC Autenticado (Token Compartido)"])
        UC2(["UC-242.2: Iniciar Reproducción Real (tunner_play)"])
        UC3(["UC-242.3: Detener / Pausar Reproducción (tunner_stop)"])
        UC4(["UC-242.4: Consultar Estado de Transporte (tunner_playback_status)"])
        UC5(["UC-242.5: Sincronización Bidireccional de ScoreSession"])
    end

    Agent --> UC1
    Agent --> UC2
    Agent --> UC3
    Agent --> UC4
    Agent --> UC5
    User --> UC1
    User --> UC2
    User --> UC3
    User --> UC5
```

---

## 2. Diagrama de Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    participant GUI as StudioCompositionRoot / TunerViewModel
    participant ServerIPC as TunnerIpcBridge (Server)
    participant ClientIPC as TunnerIpcBridge (Client)
    participant MCP as TunnerHeadlessFacade / NotationMcp
    participant Seq as ScorePlaybackCoordinator

    GUI->>ServerIPC: startServer(port, authToken)
    ClientIPC->>ServerIPC: TCP connect(127.0.0.1:port)
    ClientIPC->>ServerIPC: ipc.auth { token }
    ServerIPC-->>ClientIPC: ipc.auth.ack { ok: true }

    Note over Agent,Seq: Composición y Reproducción desde Agente MCP
    MCP->>MCP: tunner_score_create / insert_note -> ScoreSession
    MCP->>ClientIPC: emitEvent("ui.score.updated", { scoreId, score })
    ClientIPC->>ServerIPC: JSON frame (ui.score.updated)
    ServerIPC->>GUI: applyRemoteScore(score) -> notifyListeners()

    MCP->>Seq: tunner_play -> startPlayback(score, startMeasure, startSubTick)
    Seq-->>MCP: isPlaying=true, voicePool.noteOn(...)
    MCP->>ClientIPC: emitEvent("ui.playback.started", { scoreId, bpm, measureIndex })
    ClientIPC->>ServerIPC: JSON frame (ui.playback.started)
    ServerIPC->>GUI: scorePlaybackCoordinator.startPlayback(score)

    Note over GUI,MCP: Edición en vivo desde la GUI
    GUI->>GUI: Usuario edita nota -> ScoreSession.updateActiveScore()
    GUI->>ServerIPC: broadcastEvent("ui.score.updated", { score, source: "gui" })
    ServerIPC->>ClientIPC: JSON frame (ui.score.updated)
    ClientIPC->>MCP: applyRemoteScoreUpdate() (sin eco)

    MCP->>Seq: tunner_stop -> stopPlayback()
    MCP->>ClientIPC: emitEvent("ui.playback.stopped", { isPlaying: false })
    ClientIPC->>ServerIPC: JSON frame (ui.playback.stopped)
    ServerIPC->>GUI: scorePlaybackCoordinator.stopPlayback()
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
1. Para reproducción (`tunner_play`), debe existir una partitura activa en `ScoreSession` (o especificarse un `scoreId` válido existente en la sesión).
2. Para sincronización IPC autenticada con la GUI, el servidor IPC de la GUI (`TunnerIpcBridge` en modo servidor) debe estar escuchando en `127.0.0.1:<port>` con un `authToken` compartido de sesión.
3. En modo headless (`--headless-only` o sin GUI escuchando), el servidor MCP opera localmente sobre su propio `ScorePlaybackCoordinator` sin fallar ni lanzar excepciones de red.

### Postcondiciones
1. `tunner_play` inicia el secuenciador real `ScorePlaybackCoordinator` (`isPlaying == true`, reloj monotónico `Stopwatch` + `PolyphonicVoicePool` activos) y notifica a la GUI vía IPC autenticado si hay conexión.
2. `tunner_stop` detiene (o pausa con `pause: true`) el secuenciador real (`isPlaying == false`, `voicePool.panic()` / `allNotesOff()`) y notifica a la GUI.
3. Cualquier edición de partitura en el servidor MCP o en la GUI actualiza la `ScoreSession` compartida o sincronizada vía IPC sin bucles de eco.

---

## 4. Flujo Principal

1. La GUI (`StudioCompositionRoot`) inicia `TunnerIpcBridge` en modo servidor en loopback con un token aleatorio criptográfico (`TunnerIpcBridge.generateAuthToken()`).
2. El proceso `tunner_mcp_server` conecta `TunnerIpcBridge` en modo cliente pasando `--ipc-port` y `--ipc-token` (o `TUNNER_IPC_TOKEN`).
3. `TunnerIpcBridge` ejecuta el handshake `ipc.auth` -> `ipc.auth.ack` validando el token en tiempo constante.
4. El agente invoca `tunner_score_create` / `tunner_score_insert_note`; `TunnerHeadlessFacade` actualiza `ScoreSession` y emite `ui.score.updated` con el árbol `HierarchicalScore` serializado.
5. `TunnerIpcGuiSync` en la GUI recibe `ui.score.updated`, actualiza la `ScoreSession` de la GUI y `TunerViewModel`, reflejando la partitura en vivo.
6. El agente invoca `tunner_play`; `NotationEditorMcpModule` delega en `TunnerHeadlessFacade.playActiveScore()`, que arranca `ScorePlaybackCoordinator.startPlayback(...)` y emite `ui.playback.started`.
7. La GUI recibe `ui.playback.started` y ejecuta `scorePlaybackCoordinator.startPlayback(...)` en el estudio.
8. El usuario edita una nota en la GUI (`TunerViewModel.insertOrUpdateScoreNote`); `TunerViewModel` actualiza `ScoreSession` y difunde `ui.score.updated` (`source: 'gui'`) al servidor MCP, que actualiza su `ScoreSession` sin re-emitir.
9. El agente invoca `tunner_stop`; tanto el secuenciador headless como el secuenciador de la GUI se detienen limpiamente.

---

## 5. Flujos Alternativos y de Error

- **FA-1 (Sin partitura activa en `tunner_play`):** Si `scoreSession.activeScore == null` y no se pasa un `scoreId` válido, `tunner_play` retorna un error explícito (`McpException.invalidParams` / `isError: true`) sin simular éxito ni usar mocks silenciosos.
- **FA-2 (Cliente IPC sin token o token inválido):** El servidor `TunnerIpcBridge` rechaza cualquier frame no autenticado, responde `ipc.auth.error` si el token no coincide, cierra el socket de inmediato y nunca emite el evento al stream `events`.
- **FA-3 (GUI cerrada / modo headless):** Si no hay GUI escuchando en `--ipc-port`, `TunnerIpcBridge.connect` registra una advertencia en `stderr` y retorna `false`; el servidor MCP continúa operando 100% con su `ScorePlaybackCoordinator` local.
- **FA-4 (Pausa en lugar de Stop):** Si `tunner_stop` recibe `pause: true`, invoca `pausePlayback()` preservando `currentMeasureIndex` y `currentSubTick`.
