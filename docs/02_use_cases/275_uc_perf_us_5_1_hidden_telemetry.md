# UC-275: Silenciar telemetría UI en vistas inactivas

## Actor, precondiciones y postcondiciones

- **Actor primario:** músico que reproduce o graba desde DJ Console o Media Vault.
- **Actores secundarios:** `MainAppShell`, `DjConsoleViewModel`, `MediaVaultViewModel`, motor de audio.
- **Precondiciones:** el workspace está abierto; una vista puede estar activa u oculta y el audio puede seguir en ejecución.
- **Postcondiciones:** vistas ocultas no reciben actualizaciones de UI; los timers y estados requeridos para audio continúan; al volver, la UI muestra el estado más reciente.

## Diagrama de casos de uso

```mermaid
flowchart LR
    M[Músico] --> V((Cambiar vista visible))
    V --> D[Actualizar visibilidad del tab DJ]
    V --> A[Actualizar visibilidad del modal Media Vault]
    D --> TD((Consumir telemetría DJ))
    A --> TM((Consumir playhead de Media Vault))
    TD -->|visible| P[Publicar snapshot UI]
    TD -->|oculto| S[Silenciar notifier y mantener audio]
    TM -->|visible| Q[Publicar playhead]
    TM -->|oculto| R[Mantener posición y reproducción]
```

## Flujo principal

1. `MainAppShell` selecciona una pestaña y `TickerMode` comunica si DJ Console está visible.
2. `DjStudioWorkstationView` detecta el valor heredado y llama `setUiTelemetryVisible`.
3. Mientras DJ está visible, el ticker avanza deck/recording/automix y publica telemetría.
4. Al ocultar DJ, el trabajo activo requerido por audio continúa, pero no actualiza el notifier visual.
5. Cuando vuelve a estar visible, se publica una instantánea de telemetría actual.
6. Al abrir Media Vault, el modal marca visible su ViewModel y publica la posición actual.
7. Al cerrar el modal, Media Vault deja de emitir el playhead; si reproduce, conserva su reloj y los límites de loop.

## Flujos alternativos y errores

- **A1: UI oculta sin audio:** los ViewModels permanecen sin timers activos por las guardas existentes.
- **A2: UI oculta durante playback:** continúa audio y estado interno, sin repaints ni emisiones a notifiers.
- **A3: reapertura después de varios segundos:** la primera publicación representa la posición interna actual.
- **E1: disposal durante playback:** se respetan los mecanismos actuales de stop/dispose y no se programan callbacks a notifiers cerrados.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor U as Músico
    participant S as MainAppShell/TickerMode
    participant D as DjStudioWorkstationView
    participant DJ as DjConsoleViewModel
    participant M as MediaVaultWorkspaceModal
    participant MV as MediaVaultViewModel
    participant E as Audio Engine
    U->>S: Cambiar pestaña
    S-->>D: TickerMode visible=false
    D->>DJ: setUiTelemetryVisible(false)
    loop Playback/grabación/automix activos
        DJ->>DJ: Avanzar estado de audio
        DJ--xDJ: Omitir telemetryNotifier
    end
    U->>M: Cerrar modal
    M->>MV: setUiTelemetryVisible(false)
    loop Media Vault sigue reproduciendo
        MV->>MV: Avanzar playhead interno
        MV->>E: Reiniciar motor al llegar al loop
        MV--xMV: Omitir playheadMsNotifier
    end
    U->>S: Volver al tab DJ / abrir modal
    S-->>D: TickerMode visible=true
    D->>DJ: Publicar snapshot actual
    M->>MV: Publicar playhead actual
```
