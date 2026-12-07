# UC-269: Presupuesto de Rendimiento, Hidratación Perezosa y Telemetría Zero-Jank

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    U(["Usuario / Músico"]) --> UC1["Iniciar Tunner con Hidratación Perezosa"]
    U --> UC2["Reproducir Audio en Consola DJ / MediaVault a 60 FPS"]
    U --> UC3["Cargar WAV / Metadatos SMuFL sin Bloquear UI"]
    CI(["Pipeline QA / CI"]) --> UC4["Validar Presupuestos en perf_budget_regression_suite_test"]
```

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant App as MainAppShell / LazyIndexedStack
    participant Root as StudioCompositionRoot
    participant Isolate as Worker Isolate
    participant UI as ValueListenableBuilder

    App->>Root: Solicita ViewModel solo al visitar pestaña
    Root-->>App: Comparte instancia única FFI
    App->>Isolate: Decodifica WAV / parsea bravura_metadata.json
    Isolate-->>UI: Retorna PCM Float32List / metadatos
    UI->>UI: Actualiza solo HUD/playhead vía ValueNotifier
```

## 3. Especificación
- **Precondiciones:** Aplicación iniciada en `StudioCompositionRoot` con motor nativo o fallback de pruebas.
- **Flujo Principal:**
  1. Solo la pestaña activa se construye en `LazyIndexedStack`.
  2. La telemetría a 30 Hz actualiza únicamente `ValueListenableBuilder`s granulares.
  3. Operaciones pesadas de WAV/JSON se ejecutan en `Isolate.run`.
- **Postcondiciones:** Cero frame drops por carga síncrona, cero duplicación de handles FFI y memoria acotada.
- **Flujos Alternativos:** En pruebas `FakeAsync`, `runInIsolate = false` ejecuta el mismo código de forma determinista.
