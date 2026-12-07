# Caso de Uso 269: Presupuesto de Rendimiento, Hidratacion Perezosa y Pipeline Cero-Jank

## Metadatos
- **ID:** `UC-269`
- **Fase:** Fase 4 (Endurecimiento Arquitectonico y Optimizacion de Rendimiento)
- **Estado:** Aprobado
- **Fecha:** 2026-12-07
- **Relacionado:** Plan `PLAN-PERF-OPT-2026-001`; Tarea `PERF-US-6.3`; Especificacion `DOC-PERF-2026-001`; ADR `0283` (`docs/04_adrs/0283_performance_budget_lazy_hydration_and_zero_jank_pipeline.md`)
- **Autor:** Tunner QA & Release Architecture

---

## 1. Descripcion

Este caso de uso formaliza el ciclo de ejecucion consciente de presupuestos de rendimiento en **Tunner Studio** desde el arranque del `StudioCompositionRoot`, pasando por la hidratacion perezosa en `MainAppShell` y `LazyIndexedStack`, hasta la ejecucion en tiempo real de telemetria `O(1)` (`DjVmContext.getVuLevel()` y `DjLiveMixRecorderEntity.appendChunk`), descarga de tareas pesadas a `Isolate.run` y validacion continua mediante la suite de regresion `perf_budget_regression_suite_test.dart`.

---

## 2. Diagrama de Casos de Uso y Flujo de Interaccion

```mermaid
flowchart LR
    User["Musico / Operador DAW"]
    QA["Suite CI / QA Perf Budget"]

    subgraph Boot["Inicializacion Unificada"]
        CompRoot["StudioCompositionRoot (Motor FFI y DSP Unico)"]
        Shell["MainAppShell + MainShellContext (Hidratacion Perezosa)"]
        LazyStack["LazyIndexedStack (Solo Tab Activa)"]
    end

    subgraph Runtime["Ejecucion Tiempo Real Cero-Jank"]
        Telemetry["DjVmTickerTelemetryController (ValueNotifier 30 Hz)"]
        VuMeter["DjVmContext.getVuLevel (RMS O(1) sin Sintesis)"]
        Recorder["DjLiveMixRecorderEntity.appendChunk (O(1) Amortizado)"]
        Isolates["Isolate.run (WAV Decode / Media / Stems / Bravura)"]
    end

    subgraph Verification["Compuerta de Regresion"]
        PerfSuite["perf_budget_regression_suite_test.dart"]
    end

    User --> Shell
    CompRoot --> Shell
    Shell --> LazyStack
    LazyStack --> Telemetry
    Telemetry --> VuMeter
    Telemetry --> Recorder
    Shell --> Isolates
    QA --> PerfSuite
    PerfSuite --> CompRoot
    PerfSuite --> LazyStack
    PerfSuite --> VuMeter
    PerfSuite --> Recorder
```

---

## 3. Diagrama de Secuencia Detallado (Arranque Perezoso, Navegacion y Telemetria O(1))

```mermaid
sequenceDiagram
    autonumber
    actor User as Musico / Usuario
    participant Root as StudioCompositionRoot
    participant Shell as MainAppShell / MainShellContext
    participant Stack as LazyIndexedStack
    participant DjVm as DjConsoleViewModel / DjVmContext
    participant Rec as DjLiveMixRecorderEntity
    participant Worker as Background Isolate (Isolate.run)

    User->>Root: Inicia aplicacion
    activate Root
    Root->>Root: Instancia 1 NativeAudioEngineFfi + 1 NativeDspFfiBridge
    Root-->>Shell: Inyecta dependencias compartidas (Tab inicial = 0)
    deactivate Root

    Shell->>Stack: Construye con index = 0
    activate Stack
    Stack-->>Shell: Monta Tab 0; Tabs 1..5 quedan en SizedBox.shrink()
    Note over Shell: djConsoleViewModelOrNull == null (0 hidrataciones tempranas)
    deactivate Stack

    User->>Shell: Selecciona Tab 5 (Consola DJ Dual)
    Shell->>Shell: Hidrata lazy DjConsoleViewModel compartiendo nativeAudioEngine
    Shell->>Stack: Actualiza index = 5
    Stack-->>DjVm: Monta DjStudioWorkstationView bajo demanda

    opt Carga de pista o groove en Deck A
        DjVm->>Worker: Isolate.run (sintesis / decodificacion WAV)
        activate Worker
        Worker-->>DjVm: Buffer PCM Float32List listo
        deactivate Worker
    end

    loop Ticker de Telemetria 30 Hz (sin notifyListeners global)
        DjVm->>DjVm: getVuLevel('A') sobre ventana fija de 33 ms (O(1))
        DjVm->>DjVm: Actualiza telemetryNotifier.value
        opt Grabacion de Mix en Vivo Activa
            DjVm->>Rec: appendChunk(mixedChunk, nowMs)
            Note over Rec: Insercion O(1) amortizada en _chunks
        end
    end
```

---

## 4. Precondiciones y Postcondiciones

### 4.1 Precondiciones
1. `StudioCompositionRoot.create()` se encuentra inicializado con una unica instancia de `NativeAudioEngineFfi` (cuando el soporte nativo esta habilitado y disponible) y `NativeDspFfiBridge`.
2. `MainAppShell` recibe las dependencias mediante `Provider` o parametros de constructor sin instanciar controladores de pestanas no visitadas en `initState`.
3. Las operaciones pesadas de decodificacion WAV, importacion/persistencia de catalogo y carga de metadatos SMuFL operan sobre tipos transferibles entre isolates o con bandera `runInIsolate`.

### 4.2 Postcondiciones
1. Al iniciar en `index = 0`, los getters `testModularRackViewModel`, `testDjConsoleViewModel` y `testMediaVaultViewModel` permanecen en `null` y las pestanas ocultas de `LazyIndexedStack` tienen `0` montajes.
2. Al visitar una pestana por primera vez, su widget y ViewModel se hidratan exactamente una vez y conservan su estado al conmutar a otras pestanas.
3. Cada invocacion a `DjVmContext.getVuLevel()` y `DjLiveMixRecorderEntity.appendChunk()` se ejecuta en tiempo constante $O(1)$ sin disparar sintesis de grooves ni reconstrucciones completas de `DjStudioWorkstationView`.
4. Al cerrar la sesion (`dispose()`), solo los recursos propios del propietario correspondiente son liberados de manera determinista.

---

## 5. Flujo Principal (Ciclo de Ejecucion Bajo Presupuesto de Rendimiento)

1. `StudioCompositionRoot.create()` crea exactamente una instancia compartida de `NativeAudioEngineFfi`, `NativeSequencerFfi`, `NativeDspFfiBridge` y `StudioMasterDspChain`.
2. `MainAppShell` monta `MainShellBody` con `LazyIndexedStack(index: ctx.currentIndex)`. En arranque sobre la pestana `0`, solo se construye `HomeDashboardScreen`.
3. `MainShellInspector` lee exclusivamente los accesores `*OrNull` para pestanas inactivas, manteniendo `0` instanciaciones tempranas de `ModularRackViewModel`, `DjConsoleViewModel` y `MediaVaultViewModel`.
4. Cuando el usuario navega a la pestana `3` o `5`, `MainShellBody` y `MainShellInspector` hidratan bajo demanda el ViewModel correspondiente reutilizando los motores compartidos de `StudioCompositionRoot`.
5. Durante la reproduccion en Consola DJ, `DjVmTickerTelemetryController` actualiza `telemetryNotifier` cada `33 ms` invocando `getVuLevel('A')` y `getVuLevel('B')` sobre la ventana fija de `33 ms` alrededor del cabezal de reproduccion.
6. Si la grabacion en vivo esta activa, `DjLiveMixRecorderEntity.appendChunk` agrega el bloque mezclado en $O(1)$ amortizado incrementando el contador de bloques y la duracion acumulada.
7. Tareas de decodificacion WAV, importacion/persistencia del `MediaVault`, exportacion de stems y parseo de `bravura_metadata.json` se ejecutan fuera del hilo UI mediante `Isolate.run`.

---

## 6. Flujos Alternativos y de Error

- **FA-01 (Deck sin muestras cargadas en `getVuLevel`):** Si `deck.isPlaying` es `false` o `deckSamplesA`/`deckSamplesB` es `null` o vacio, `DjVmContext.getVuLevel()` retorna `0.0` de inmediato sin invocar `DjAudioProcessor.generateDemoGroove()`, evitando trabajo oculto incluso cuando `isExplicitDemoMode == true`.
- **FA-02 (Reproduccion solicitada durante sintesis/carga asincrona en curso):** Si `playDeck` es invocado mientras `loadDeckTrack` sigue ejecutando su `Isolate.run`, `DjDeckAudioService` espera la promesa pendiente (`_pendingLoadA` / `_pendingLoadB`) antes de disparar la reproduccion del canal.
- **FA-03 (Entorno nativo FFI no disponible):** `StudioCompositionRoot` degrada limpiamente cerrando el candidato `NativeAudioEngineFfi` y utilizando `StudioAudioEngine` / `MemoryStudioAudioEngine` segun configuracion sin duplicar bridges.
- **FA-04 (Ejecucion en pruebas sincronas `FakeAsync`):** Los servicios de audio y media aceptan `runInIsolate = false` (inyectado desde el test) para ejecutar exactamente la misma logica de decodificacion y sintesis de forma determinista sin dependencias de `FLUTTER_TEST` en `lib/`.
