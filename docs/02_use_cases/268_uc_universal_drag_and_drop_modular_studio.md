# Caso de Uso 268: Bus Universal de Drag and Drop en el Estudio Modular

## Metadatos
- **ID:** `UC-268`
- **Fase:** Fase 4 (Endurecimiento Arquitectonico e Hiperconectividad DAW)
- **Estado:** Aprobado
- **Fecha:** 2026-12-07
- **Relacionado:** Issues `#527` y `#528`; ADR `0282` (`docs/04_adrs/0282_universal_modular_drag_and_drop_bus.md`)
- **Autor:** Tunner Architecture Team

---

## 1. Descripcion

Este caso de uso formaliza la interaccion unificada de arrastrar y soltar (*Drag and Drop*) y su equivalente accesible por teclado en toda la estacion de trabajo **Tunner Studio** mediante el bus modular `lib/core/drag_drop/`. Permite transferir activos musicales tipados (`StudioDragPayload`: stems de audio, partituras MusicXML/MIDI/ABC, tomas de practica, progresiones de acordes, parches SF2, modulos de rack y archivos externos del sistema operativo) desde cualquier modulo emisor hacia cualquier modulo receptor compatible, incluyendo navegacion automatica entre pestanas (*Spring-Loaded Tabs* a `450 ms`), modificadores de operacion (`Alt` para copiar, `Shift` para enlazar/forzar), seleccion multiple en lote (*batch*), ingreso desde el sistema operativo (`IExternalOsFileDropPort`), transferencia accesible por teclado (`Ctrl+Shift+M`) y reversion atomica mediante `StudioDropUndoStack`.

---

## 2. Diagrama de Casos de Uso y Flujo de Interaccion

```mermaid
flowchart LR
    Musician["Musico / Productor"]
    OsDesktop["Gestor de Archivos del SO"]

    subgraph InputChannels["Canales de Inicio de Sesion"]
        MouseDrag["Arrastre con Raton / Trackpad (Slop 6.0 px)"]
        TouchDrag["Arrastre Tactil (Long-Press 220 ms)"]
        KbdMove["Transferencia por Teclado (Ctrl+Shift+M)"]
        OsDrop["Suelta Externa del SO (IExternalOsFileDropPort)"]
    end

    subgraph CoreDragDropBus["Bus Modular Universal (lib/core/drag_drop/)"]
        SessionCtrl["StudioDragSessionController"]
        Payload["StudioDragPayload (Simple o Batch)"]
        Registry["StudioDropCompatibilityRegistry"]
        SpringTab["Spring-Loaded Tabs (450 ms)"]
        Router["StudioDragDropRouter"]
        UndoStack["StudioDropUndoStack"]
    end

    subgraph StudioTargets["Destinos Registrados (N + M)"]
        DjDecks["Consola DJ (Deck A / Deck B)"]
        ScoreCanvas["Motor de Partituras SMuFL"]
        MediaVault["Boveda Multimedia / Timeline"]
        ModularRack["Rack Modular & Patchbay"]
        EnsembleHub["10 Estudios Simulables"]
    end

    Musician --> MouseDrag
    Musician --> TouchDrag
    Musician --> KbdMove
    OsDesktop --> OsDrop

    MouseDrag --> SessionCtrl
    TouchDrag --> SessionCtrl
    KbdMove --> SessionCtrl
    OsDrop --> Payload
    SessionCtrl --> Payload
    Payload --> Registry
    SessionCtrl --> SpringTab
    SpringTab --> Registry
    Registry --> Router
    Router --> UndoStack

    Router --> DjDecks
    Router --> ScoreCanvas
    Router --> MediaVault
    Router --> ModularRack
    Router --> EnsembleHub
```

---

## 3. Diagrama de Secuencia Detallado (Arrastre Cross-Tab con Spring-Loaded Tab y Undo)

```mermaid
sequenceDiagram
    autonumber
    actor User as Musico / Usuario
    participant SourceUI as Modulo Origen (MediaVault / Biblioteca)
    participant Session as StudioDragSessionController
    participant Shell as MainAppShell (Spring-Loaded Tabs)
    participant Registry as StudioDropCompatibilityRegistry
    participant Router as StudioDragDropRouter
    participant Target as Destino Registrado (Deck A / Partitura)
    participant Undo as StudioDropUndoStack

    User->>SourceUI: Inicia gesto (Raton >= 6.0 px o Tactil >= 220 ms)
    SourceUI->>Session: beginSession(StudioDragPayload, modifiers)
    activate Session
    Session->>Session: Transicion idle -> dragging

    User->>Shell: Mantiene puntero sobre pestana destino
    Shell->>Session: notifyTabHover(targetTabId)
    Note over Session,Shell: Temporizador no bloqueante de 450 ms
    Session-->>Shell: switchActiveTab(targetTabId)

    User->>Target: Posiciona puntero sobre zona receptora
    Target->>Registry: evaluateCompatibility(targetId, payload, modifiers)
    activate Registry
    Registry-->>Target: CompatibilityDecision(isCompatible: true, actionLabel)
    deactivate Registry
    Target->>Session: updateHoverState(hoveringCompatible, targetId)

    User->>Target: Suelta puntero (Drop)
    Target->>Router: dispatchDrop(targetId, payload, modifiers)
    activate Router
    Router->>Registry: resolveHandler(targetId, payload)
    Registry-->>Router: RegisteredDropHandler
    Router->>Target: execute(payload, intent)
    activate Target
    Target-->>Router: StudioDropResult(success, undoCommand)
    deactivate Target
    Router->>Undo: push(undoCommand)
    Router-->>Session: completeSession(StudioDropResult)
    deactivate Router
    Session->>Session: Transicion committing -> completed -> idle
    deactivate Session

    opt Reversion de la operacion (Ctrl+Z)
        User->>Undo: undoLastDrop()
        activate Undo
        Undo->>Target: undoCommand.undo()
        Target-->>Undo: Estado previo restaurado
        deactivate Undo
    end
```

---

## 4. Precondiciones y Postcondiciones

### 4.1 Precondiciones
1. `StudioDragSessionController`, `StudioDropCompatibilityRegistry`, `StudioDragDropRouter` y `StudioDropUndoStack` estan inicializados en el contenedor de dependencias de la sesion activa.
2. Cada modulo participante (fuentes y destinos) ha registrado sus descriptores de compatibilidad en `StudioDropCompatibilityRegistry` al montarse o durante el arranque del shell.
3. Si se trata de una suelta externa desde el sistema operativo, el adaptador concreto de `IExternalOsFileDropPort` para la plataforma activa se encuentra enlazado al `MainAppShell`.
4. Para el flujo de teclado (`Ctrl+Shift+M`), existe al menos un elemento arrastrable con foco semantico activo en la vista actual.

### 4.2 Postcondiciones
1. El destino compatible recibe y aplica el `StudioDragPayload` conforme a la intencion resuelta (`move`, `copy`, `link` o `replace`) sin acoplamiento directo con el modulo emisor.
2. `StudioDragSessionController` retorna de forma determinista al estado `idle`, liberando cualquier temporizador de *spring-loaded tab* o suscripcion de *hover*.
3. Si la operacion es reversible, se apila un `StudioDropCommand` atomico en `StudioDropUndoStack` que permite revertir y rehacer la transferencia sin inconsistencias.
4. En caso de cancelacion o error, el estado de los modulos origen y destino permanece inalterado (garantia de atomicidad).

---

## 5. Flujo Principal (Arrastre Directo Entre Modulos)

1. El usuario presiona el puntero sobre un activo arrastrable (por ejemplo, un stem en `MediaVault`, un acorde en `ChordAnalyzer` o una partitura en `SongLibrary`).
2. `StudioDragSessionController` entra en `pendingGesture` y evalua el umbral de activacion segun el dispositivo de entrada:
   - **Raton / Trackpad:** desplazamiento euclidiano $\ge 6.0\text{ px}$.
   - **Pantalla tactil:** pulsacion sostenida $\ge 220\text{ ms}$ sin exceder el umbral de *scroll*.
3. Al superar el umbral, el origen construye un `StudioDragPayload` inmutable y llama a `beginSession()`. El controlador transiciona a `dragging` y renderiza el indicador de arrastre tokenizado (`US-9`).
4. Si el usuario desplaza el puntero sobre una pestana inactiva de `MainAppShell` y permanece durante `450 ms`, el controlador dispara el cambio de pestana (*Spring-Loaded Tab*) manteniendo viva la sesion de arrastre.
5. Al ingresar el puntero en el area de un destino registrado, este consulta `StudioDropCompatibilityRegistry.evaluateCompatibility(targetId, payload, modifiers)`.
6. Si el destino es compatible, `StudioDragSessionController` pasa a `hoveringCompatible` y el destino muestra su borde de aceptacion y etiqueta semantica de accion (por ejemplo, *"Cargar Stem en Deck A"*).
7. El usuario suelta el puntero. `StudioDragDropRouter.dispatchDrop()` revalida la compatibilidad, invoca al manejador registrado del destino y obtiene un `StudioDropResult`.
8. Si `StudioDropResult` es exitoso y contiene un `StudioDropCommand`, `StudioDragDropRouter` lo registra en `StudioDropUndoStack`.
9. La sesion finaliza limpiamente y vuelve a `idle`.

---

## 6. Flujos Alternativos

### FA-01: Modificadores de Teclado Durante el Arrastre (`Alt` / `Shift`)
- **FA-01.1 (Tecla `Alt`):** Cambia la intencion de `move` a `copy` (duplicacion del activo conservando intacta la instancia original). El indicador visual actualiza su badge a modo copia en tiempo real.
- **FA-01.2 (Tecla `Shift`):** Cambia la intencion a `link` o insercion/reemplazo forzado segun la politica declarada por el destino en `StudioDropCompatibilityRegistry` (por ejemplo, reemplazar un clip existente en el Timeline o vincular un parametro de *Smart Control* en el Rack Modular).
- Si el usuario presiona o suelta `Alt` o `Shift` mientras mantiene el *hover* sobre un destino, `StudioDragSessionController` re-evalua inmediatamente la compatibilidad sin reiniciar la sesion.

### FA-02: Arrastre y Suelta en Lote (*Batch Selection*)
- El usuario selecciona multiples elementos homogeneos o heterogeneos (por ejemplo, 4 stems WAV o varios compases/clips) e inicia un unico gesto de arrastre.
- El origen empaqueta los elementos en un `StudioDragPayload` de tipo `batchSelection` con contador visible en el overlay de arrastre.
- `StudioDropCompatibilityRegistry` verifica si el destino soporta ingestion en lote (`supportsBatch: true`) y valida cada elemento.
- `StudioDragDropRouter` ejecuta el despacho en lote y consolida todas las mutaciones en un unico `CompositeStudioDropCommand` dentro de `StudioDropUndoStack`, de modo que un solo `Ctrl+Z` revierte el lote completo de forma atomica.

### FA-03: Suelta Externa desde el Sistema Operativo (`IExternalOsFileDropPort`)
- El usuario arrastra uno o mas archivos (`.wav`, `.flac`, `.mp3`, `.musicxml`, `.mxl`, `.mid`, `.abc`, `.sf2`, `.tun`) desde el explorador de archivos del sistema operativo hacia la ventana de Tunner Studio.
- El adaptador nativo de `IExternalOsFileDropPort` intercepta el evento del SO, canoniza y verifica las rutas, valida extensiones y limites de tamano (cumpliendo con las politicas de confinamiento y lectura segura del repositorio), y construye un `StudioDragPayload` de tipo `externalOsFiles`.
- El bus inyecta el payload en `StudioDragSessionController` y aplica el mismo flujo de compatibilidad, *hover*, *routing* y `StudioDropUndoStack` que los arrastres internos.

### FA-04: Transferencia Accesible por Teclado (`Ctrl+Shift+M`)
- El usuario enfoca un activo mediante navegacion por teclado (`Tab` / flechas) y presiona `Ctrl+Shift+M`.
- `StudioDragSessionController` construye el `StudioDragPayload` del elemento enfocado y consulta `StudioDropCompatibilityRegistry` para enumerar todos los destinos compatibles en el estudio (incluso en pestanas actualmente ocultas).
- Se abre un selector modal accesible con busqueda incremental donde el usuario elige el destino y, opcionalmente, el modificador de intencion (`move`, `copy`, `link`).
- Al confirmar con `Enter`, `StudioDragDropRouter` ejecuta exactamente la misma ruta de despacho y apila el `StudioDropCommand` en `StudioDropUndoStack`, garantizando paridad funcional total sin uso de puntero.

---

## 7. Flujos de Error y Casos de Borde

### FE-01: Destino Incompatible
- `StudioDropCompatibilityRegistry` retorna `isCompatible: false` junto con un motivo legible (por ejemplo, *"El Deck DJ solo acepta pistas de audio PCM/WAV/MP3"*).
- `StudioDragSessionController` transiciona a `hoveringIncompatible`, aplica estilo visual de rechazo tokenizado y, si el usuario suelta en esa zona, `StudioDragDropRouter` aborta sin mutar estado y retorna la sesion a `idle`.

### FE-02: Cancelacion en Vuelo (`Escape` o Suelta Fuera de Destino)
- Si el usuario presiona `Escape`, pierde el foco de la ventana o suelta el puntero sobre una zona sin destino registrado, `StudioDragSessionController` cancela cualquier temporizador activo de *spring-loaded tab*, transiciona a `cancelled` -> `idle` y no altera `StudioDropUndoStack`.

### FE-03: Archivo Externo Invalido, Corrupto o Fuera de Limites
- Si `IExternalOsFileDropPort` recibe un archivo con extension no soportada, ruta simbolica invalida, archivo vacio o tamano superior al limite de seguridad, rechaza el payload antes del despacho, registra el evento en `IStudioLogger` y notifica al usuario mediante un mensaje no bloqueante en el shell sin interrumpir el audio en curso.

### FE-04: Fallo en la Ejecucion del Destino durante `dispatchDrop`
- Si el manejador del destino lanza una excepcion controlada (por ejemplo, canal ocupado o error de decodificacion), `StudioDragDropRouter` captura el fallo, ejecuta rollback parcial si era un lote, evita apilar un comando corrupto en `StudioDropUndoStack`, registra la traza estructurada y devuelve `StudioDropResult.failure(reason)`.

### FE-05: Destruccion del Widget Destino Durante una Sesion Activa
- Si un destino se desmonta mientras `StudioDragSessionController` esta en `dragging`, su `dispose()` se desregistra automaticamente de `StudioDropCompatibilityRegistry` para prevenir referencias colgantes (*dangling callbacks*) o excepciones de estado desmontado.

---

## 8. Requerimientos Verificables

- **REQ-01 (Desacoplamiento $N+M$):** Cero imports cruzados entre features para soportar operaciones de arrastre y suelta.
- **REQ-02 (Precision de Umbrales):** Cumplimiento exacto de `450 ms` (*Spring-Loaded Tabs*), `220 ms` (*Touch Long-Press*) y `6.0 px` (*Mouse Slop*).
- **REQ-03 (Atomicidad y Undo):** Toda suelta valida reversible (simple o en lote) debe poder deshacerse y rehacerse de forma determinista mediante `StudioDropUndoStack`.
- **REQ-04 (Accesibilidad Completa):** El atajo `Ctrl+Shift+M` debe cubrir el 100% de las parejas fuente-destino soportadas por puntero.
- **REQ-05 (Cero Bloqueo de Audio):** Ninguna evaluacion de compatibilidad o transicion de sesion puede bloquear el hilo de audio ni introducir *jank* por debajo de 60 FPS en el hilo de UI.
