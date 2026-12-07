# Especificacion Tecnica: Presupuestos de Rendimiento, Hidratacion Perezosa y Pipeline Cero-Jank

## Metadatos del Documento

- **ID del Documento:** `DOC-PERF-2026-001`
- **Titulo Oficial:** `Arquitectura de Presupuestos de Rendimiento, Hidratacion Perezosa y Pipeline Cero-Jank en Tunner Studio`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-07`
- **Ultima Modificacion:** `2026-12-07`
- **Fase Asociada:** `Global / Fase 4 (Endurecimiento de Rendimiento)`
- **Autor / Revisor Principal:** `Senior QA & Release Architect - Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion consolida la arquitectura de optimizacion y presupuestos de rendimiento implementada en **Tunner Studio** a traves del plan `PLAN-PERF-OPT-2026-001` (PRs `#567` a `#581` y endurecimiento QA en `PERF-US-6.3`). Su proposito es garantizar arranque determinista de baja latencia, renderizado fluido a 60/120 FPS sin reconstrucciones masivas del arbol de widgets, aislamiento de computo pesado e I/O fuera del hilo principal (UI Isolate) y cotas estrictas de memoria y complejidad algoritmica.

El diseno abarca cinco frentes coordinados: (1) comparticion de una instancia unica del motor nativo FFI C11 y puente DSP en `StudioCompositionRoot` junto con diferimiento de sintesis WAV de arranque; (2) hidratacion perezosa de ViewModels y montaje diferido de pestanas mediante `LazyIndexedStack`; (3) desacoplamiento de telemetria de alta frecuencia (`30 Hz`) mediante `ValueNotifier` granulares y selectores; (4) descarga de decodificacion WAV, importacion multimedia, persistencia JSON, exportacion de stems y parseo SMuFL a `Isolate.run`; y (5) acumulacion $O(1)$ amortizada en grabacion en vivo, caches acotados y flags nativos C99/C11 seguros para guardas `isfinite`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Antes de la ejecucion de `PLAN-PERF-OPT-2026-001`, el ciclo de arranque y operacion en tiempo real de **Tunner Studio** presentaba los siguientes cuellos de botella:
1. **Inicializacion ansiosa en arranque:** `MainAppShell` instanciaba simultaneamente `ModularRackViewModel`, `DjConsoleViewModel` y `MediaVaultViewModel` en `initState` incluso cuando el usuario iniciaba en el Hub (`index = 0`), mientras `IndexedStack` montaba los arboles de las 6 pestanas desde el primer frame.
2. **Duplicacion de motores nativos y sintesis WAV sincrona:** Cada cliente secundario podia instanciar grafos nativos propios y se sintetizaban buffers WAV de metrónomo y grooves demo sincronamente durante la construccion de servicios.
3. **Contencion del hilo UI por telemetria y parseo:** El ticker de `30 Hz` de la consola DJ invocaba `notifyListeners()` globalmente sobre `DjConsoleViewModel` y `getVuLevel()` generaba grooves sinteticos cuando no habia muestras cargadas; en paralelo, `MediaVaultViewModel` emitia `notifyListeners()` cada `33 ms` para avanzar el cabezal de linea de tiempo y `ModularStudioRackView` usaba `context.watch`.
4. **Operaciones bloqueantes en el Isolate de UI:** Decodificacion WAV en `NativeStudioAudioChannel`, importacion/persistencia de boveda, exportacion de stems, exportacion de Alexandria y parseo de `bravura_metadata.json` se ejecutaban de forma sincrona sobre el hilo de interfaz.
5. **Complejidad cuadratica y crecimiento no acotado:** `DjLiveMixRecorderEntity.appendChunk` copiaba toda la lista acumulada (`List.from`) en cada fragmento ($O(N^2)$ sobre $N$ fragmentos) y diversas colas de historial carecian de tope superior.

### 2.2 Fundamento Teorico / Fisico / Matematico
- **Presupuesto de frame a 60/120 FPS:**
  $$T_{\text{frame, 60Hz}} = \frac{1000\text{ ms}}{60} \approx 16.67\text{ ms}, \qquad T_{\text{frame, 120Hz}} = \frac{1000\text{ ms}}{120} \approx 8.33\text{ ms}$$
  Cualquier operacion sincrona en el UI Isolate superior a $4\text{ ms}$ compromete el presupuesto de rasterizado.
- **Calculo $O(1)$ de nivel VU RMS en ventana fija de $33\text{ ms}$:**
  Con frecuencia de muestreo $f_s$ (tipicamente $44100\text{ Hz}$ o $48000\text{ Hz}$), la ventana instantanea tiene longitud constante:
  $$W = \operatorname{round}(0.033 \cdot f_s) \approx 1455\text{ a }1584\text{ muestras}$$
  $$\text{RMS}(t) = \sqrt{\frac{1}{W} \sum_{i=0}^{W-1} x[k_0 + i]^2}$$
  El costo computacional es $\Theta(W) = O(1)$ respecto a la duracion total de la pista cargada.
- **Complejidad amortizada en grabacion en vivo:**
  La insercion incremental en `List<Float32List>` con crecimiento geometrico mantiene costo amortizado $O(1)$ por fragmento y $O(N)$ acumulado para $N = 10\,000$ fragmentos, evitando la copia $O(N^2)$ de $\sum_{k=1}^{N} k = \frac{N(N+1)}{2}$.
- **Aritmetica flotante segura en DSP nativo:**
  La compilacion C99/C11 con `-O3 -ffast-math -fno-finite-math-only -fomit-frame-pointer` preserva vectorizacion y ausencia de `errno` matematico mientras mantiene operativas las guardas explicitas `!isfinite(x)` contra valores `NaN`/`Inf` en `tunner_audio_engine.c`, `tunner_sequencer.c`, `tunner_sf2_synth.c` y `tunner_dj_fx.c`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Instancia FFI y DSP Unica):** `StudioCompositionRoot` crea una unica instancia de `NativeAudioEngineFfi`, `NativeSequencerFfi`, `NativeDspFfiBridge` y `StudioMasterDspChain` (`IStudioMasterDspChain`), compartida por referencia hacia todos los ViewModels y el kernel de terminal.
- **REQ-02 (Hidratacion Perezosa y Montaje Bajo Demanda):** `MainAppShell` no instancia `ModularRackViewModel`, `DjConsoleViewModel` ni `MediaVaultViewModel` en el arranque sobre la pestana `0`. `LazyIndexedStack` solo construye y monta el subarbol de la pestana activa (`0` en arranque) y preserva el `State` de las pestanas ya visitadas; al navegar a la pestana `3` o `5`, la vista y `MainShellInspector` hidratan exactamente el ViewModel correspondiente.
- **REQ-03 (Sintesis Diferida, Bloqueo de Plugins Redundantes y Sincronizacion de Carga):** `AudioSynthesizerService` omite la sintesis WAV de metronomo en el constructor cuando el motor nativo esta activo; `PracticeRecorderService` y `DjDeckAudioService` impiden la instanciacion de plugins redundantes (`record` / `audioplayers`) cuando opera el motor nativo FFI o `disablePlatformPlugin == true`, y `DjDeckAudioService` utiliza `NativeStudioAudioEngine` por defecto cuando `resolvedGraph != null`. `StudioWorkspaceSeedProvider` sintetiza semillas en `Isolate.run`; `DjDeckAudioService` difiere la generacion de grooves demo a `loadDeckTrack` por deck en `Isolate.run` y sincroniza `playDeck` con cargas pendientes (`_pendingLoadA` / `_pendingLoadB`).
- **REQ-04 (Telemetria Desacoplada sin Reconstruccion Global):** La telemetria DJ a `30 Hz` actualiza `DjVmContext.telemetryNotifier` sin invocar `notifyListeners()`, y `DjVmContext.getVuLevel()` opera en $O(1)$ retornando `0.0` sin sintetizar audio cuando no hay buffer cargado. `MediaVaultViewModel` publica el playhead en `playheadMsNotifier` (`ValueNotifier<int>`) y `ModularStudioRackView` usa `context.select<ModularRackViewModel, ...>`. En la cadena maestra y afinador (`PERF-US-5.2`), `StudioAudioDeviceMatrixService` reutiliza buffers preasignados (`_scratchLeft`/`_scratchRight` `Float32List` views) y limita la emision del medidor maestro a intervalos `>= 35 ms`, mientras `TunerAudioDspController` sustituye la recreacion por frame del `Timer` de silencio por un contador discreto cada `50 ms` (`consecutiveSilenceChecks >= 7`).
- **REQ-05 (Descarga a Background Isolates e I/O Asincrono):** `NativeStudioAudioChannel._decodeWavIntoRam`, `UniversalMediaIoService.importBytes`, `UniversalScoreImporterService._transcribeAudioOffMainThread`, `MediaVaultViewModel` (`persistCatalogToDisk` / `_restoreCatalogFromDisk`), `ScoreEditorController.exportStemsAndMidi` y `BravuraFontLoader._loadMetadataInternal` delegan computo pesado a `Isolate.run` con bandera inyectable `runInIsolate` (sin referencias a `FLUTTER_TEST` en `lib/`). `AlexandriaLibraryFileExporter` emplea escritura asincrona (`writeAsBytes` / `writeAsString`).
- **REQ-06 (Complejidad $O(1)$, Deduplicacion PCM y Estructuras Acotadas):** `DjLiveMixRecorderEntity.appendChunk` opera en $O(1)$ amortizado; `MainShellContext.terminalExternalHistory` esta acotado a `500` entradas; `ScoreUndoRedoHistory` acota tanto `_undoStack` como `_redoStack` a `maxHistoryLength` (`50`); `TunerVmContext` acota `measureHistory` a `256` y `sessionHistory` a `50`. Adicionalmente (`PERF-US-4.1`), `MediaAssetEntity.pcmSamples` almacena PCM en `Float32List` (50% menos memoria frente a `Float64List`) sin duplicar conversiones en `UniversalMediaIoService`/`TimelineMixdownIsolateHelper`, y `NativeStudioAudioChannel` libera `_lastRawBytes = null` una vez decodificados los frames WAV nativos.
- **REQ-07 (Liberacion Determinista de Recursos):** `HomeDashboardScreen` reutiliza instancias de `Provider` si existen y solo ejecuta `dispose()` sobre ViewModels de respaldo creados localmente; `MainShellContext.disposeViewModels()` libera unicamente los ViewModels propiedad del shell.

### 3.2 Casos de Borde y Condiciones de Error
- **Buffer nulo o deck detenido en `getVuLevel`:** Si `!deck.isPlaying`, `samples == null` o `samples.isEmpty`, retorna `0.0` de inmediato sin asignar buffers ni invocar `generateDemoGroove`.
- **Lista inmutable en `DjLiveMixRecorderEntity`:** Si se invoca `appendChunk` sobre una instancia con `_chunks` vacio (`const []`) o inmutable, crea un buffer crecedero `<Float32List>[]` y conserva operacion $O(1)$ en las llamadas siguientes.
- **Preservacion de `pcmSamples` entre Isolates:** Tanto `UniversalMediaIoService.importBytes` como `MediaVaultViewModel._restoreCatalogFromDisk` transfieren entidades `MediaAssetEntity` directamente a traves de `Isolate.run`, evitando serializacion intermedia JSON que descartaba `pcmSamples`.
- **Zonas `FakeAsync` en pruebas de widgets:** Las banderas `runInIsolate` permiten ejecutar las mismas rutas de forma determinista en tests sincronos de Flutter sin introducir ramas condicionales de compilacion o entorno en `lib/`.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/**/domain/`)
- `DjLiveMixRecorderEntity` (`lib/features/dj_console/domain/dj_live_mix_recorder_entity.dart`): encapsula `_chunks`, expone `List.unmodifiable(_chunks)` en el getter `recordedChunks` y ejecuta insercion $O(1)$ amortizada en `appendChunk`.
- `IStudioMasterDspChain` (`lib/core/audio/domain/i_studio_master_dsp_chain.dart`): contrato puro de dominio extraido para desacoplar `MainAppShell` y `TunnerOsKernel` de `StudioMasterDspChain` en `infrastructure/` (cumplimiento estricto de `ARCH-04`).
- `ScoreUndoRedoHistory` (`lib/features/score_editor/domain/score_editor_domain.dart`): control de cota `maxHistoryLength` en pilas `undo` y `redo`.

### 4.2 Capa de Infraestructura / Datos (`lib/**/data/` y `lib/**/infrastructure/`)
- `hook/build.dart` y `assets/fonts/bravura_metadata.json`: compilacion nativa C99/C11 con `-O3`, `-ffast-math`, `-fno-finite-math-only`, `-fomit-frame-pointer` y metadatos SMuFL minificados.
- `StudioCompositionRoot` (`lib/app/studio_composition_root.dart`): propietario unico de `nativeAudioEngine`, `nativeSequencer`, `nativeDspBridge` y `masterDspChain`.
- `DjDeckAudioService`, `NativeStudioAudioChannel`, `AudioSynthesizerService`, `UniversalMediaIoService`, `StudioWorkspaceSeedProvider` y `AlexandriaLibraryFileExporter`: sintesis diferida, `Isolate.run` e I/O asincrono.

### 4.3 Capa de Presentacion (`lib/**/presentation/`)
- `LazyIndexedStack` (`lib/features/navigation/presentation/widgets/lazy_indexed_stack.dart`): construye unicamente indices visitados y mantiene su `State`.
- `MainShellContext`, `MainShellBody` y `MainShellInspector`: hidratacion perezosa y suscripciones selectivas.
- `DjVmTickerTelemetryController`, `DjVmContext`, `MediaVaultViewModel`, `MediaVaultWorkspaceModal`, `ModularStudioRackView` y `BravuraFontLoader`: `ValueNotifier` dedicados para alta frecuencia (`30 Hz`), `context.select` y carga asincrona de fuentes SMuFL.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia de frame UI:** $0\text{ ms}$ de bloqueo sincrono en el UI Isolate durante arranque, ticks de telemetria a `30 Hz` o decodificacion WAV/JSON.
- **Complejidad de `appendChunk`:** $10\,000$ invocaciones consecutivas en `< 250 ms` (cota de suite $< 1000\text{ ms}$), con razon lineal respecto al numero de fragmentos.
- **Complejidad de `getVuLevel`:** Costo $O(1)$ en longitud de pista; retorno inmediato `0.0` en ausencia de muestras sin sintesis oculta.
- **Hidratacion de arranque:** `0` ViewModels secundarios (`ModularRackViewModel`, `DjConsoleViewModel`, `MediaVaultViewModel`) instanciados en arranque sobre `initialIndex = 0`; `0` widgets de pestanas no visitadas construidos en `LazyIndexedStack`.
- **Motor nativo unico:** Exactamente `1` instancia de `NativeAudioEngineFfi` y `1` instancia de `NativeDspFfiBridge` compartidas en todo el grafo de `StudioCompositionRoot`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] `flutter analyze --no-pub`: 0 errores, 0 advertencias, 0 infos tras habilitacion estricta (`strict-casts`, `strict-inference`, `strict-raw-types`, `discarded_futures`, `avoid_dynamic_calls`).
- [x] Suite de arquitectura (`test/core/architecture/`): pureza de dominio, cero `FLUTTER_TEST` en `lib/`, grafo aciclico (`ARCH-07`), fronteras limpias (`ARCH-04`) y limite `<= 700 LOC` (`ARCH-10`).
- [x] Suite de regresión de presupuestos (`test/core/performance/perf_budget_regression_suite_test.dart`): validacion determinista de `appendChunk` (10,000 chunks), `getVuLevel()` $O(1)$ sin sintesis, `LazyIndexedStack` y motor FFI unico en `StudioCompositionRoot`.
- [x] Suites funcionales completas: `test/app/`, `test/features/navigation/`, `test/features/modular_rack/`, `test/features/media_vault/`, `test/features/dj_console/`, `test/features/sheet_music/`, `test/features/practice_recorder/`, `test/features/workspaces/`, `test/features/tuner/` y `test/core/audio/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Proyecto Tunner - Constitucion de Ingenieria (`AGENTS.md`) y ADR-0283 (`docs/04_adrs/0283_performance_budget_lazy_hydration_and_zero_jank_pipeline.md`).*
2. *Caso de Uso Canonico UC-269 (`docs/02_use_cases/269_uc_performance_budget_and_lazy_hydration.md`).*
3. *Especificacion oficial de Dart Isolates (`dart:isolate`) y Native Assets (`hooks`, `native_toolchain_c`).*
4. *Estandar SMuFL (Standard Music Font Layout - W3C) y algoritmo RMS en ventana deslizante de tiempo real.*
