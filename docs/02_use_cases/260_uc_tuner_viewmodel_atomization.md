# UC-260: Atomización de TunerViewModel en Controladores Cohesivos (US-10)

- **ID:** `UC-260`
- **Issue Relacionado:** `#277` (`[S1] US-10: Atomizar TunerViewModel`)
- **ADR Relacionado:** [ADR-0275](../04_adrs/0275_tuner_viewmodel_controller_decomposition.md)

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
  UI["TunerScreen / Modales / Widgets"]
  VM["TunerViewModel (Fachada <= 700 LOC)"]
  CTX["TunerVmContext (Estado y Callbacks)"]
  C1["TunerAudioDspController"]
  C2["TunerCalibrationInstrumentController"]
  C3["TunerMetronomePracticeController"]
  C4["TunerScoreWorkspaceController"]
  C5["TunerPreferencesPersistenceController"]

  UI --> VM
  VM --> C1
  VM --> C2
  VM --> C3
  VM --> C4
  VM --> C5
  VM --> CTX
  C1 --> CTX
  C2 --> CTX
  C3 --> CTX
  C4 --> CTX
  C5 --> CTX
```

## 2. Diagrama de Secuencia (Inicialización y Delegación)

```mermaid
sequenceDiagram
  participant Caller as UI / Test
  participant VM as TunerViewModel
  participant Ctx as TunerVmContext
  participant Ctrl as Controlador Cohesivo
  participant Domain as Servicio de Dominio

  Caller->>VM: new TunerViewModel(...)
  VM->>Ctx: Inicializa estado compartido y dependencias
  VM->>Ctrl: Instancia controladores con Ctx
  VM->>Ctx: Registra callbacks (onNotifyListeners, onUpdateTelemetry, ...)
  VM->>Ctrl: initListeners() / loadPersistedState()
  Caller->>VM: Invoca método público (ej. setInstrumentProfile / toggleRecording)
  VM->>Ctrl: Delega operación
  Ctrl->>Domain: Ejecuta lógica de dominio
  Ctrl->>Ctx: Actualiza estado compartido y dispara notifyListeners()
```

## 3. Especificación del Caso de Uso

- **Precondiciones:**
  - `TunerViewModel` recibe sus dependencias opcionales mediante inyección en el constructor sin depender de localizadores de servicio ni de `infrastructure/data`.
- **Postcondiciones:**
  - `tuner_viewmodel.dart` y cada controlador en `lib/features/tuner/presentation/controllers/` tienen `<= 700` LOC.
  - Cero directivas `part` / `part of` bajo `lib/`.
  - Cero ciclos Tarjan (`ARCH-02`) y cero violaciones `ARCH-04` / `ARCH-03`.
  - Toda la API pública de `TunerViewModel` mantiene comportamiento y firmas idénticas.
- **Flujo Principal:**
  1. `TunerViewModel` construye `TunerVmContext` con todas las dependencias inyectadas y controladores externos (`PracticeRecorderController`, `ScoreEditorController`, `VocalPedagogyController`).
  2. `TunerViewModel` instancia los 5 controladores internos pasando `TunerVmContext`.
  3. `TunerViewModel` conecta los callbacks cruzados en `TunerVmContext` evitando imports circulares.
  4. Toda llamada pública en `TunerViewModel` delega al controlador correspondiente o expone el getter/setter desde `TunerVmContext`.
- **Flujos Alternativos / de Error:**
  - Si `TunerViewModel.dispose()` es llamado, `TunerVmContext.isDisposed` pasa a `true`, se cancelan suscripciones y temporizadores, y se liberan los controladores hijos sin emitir notificaciones posteriores.
