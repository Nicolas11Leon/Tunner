# ADR 0283: Presupuestos de Rendimiento, Hidratacion Perezosa y Pipeline Cero-Jank

- **Estado:** Aceptado
- **Fecha:** 2026-12-07
- **Fase Asociada:** Fase 4 (Endurecimiento Arquitectonico y Optimizacion de Rendimiento)
- **Relacionado:** Plan `PLAN-PERF-OPT-2026-001`; PRs `#567`-`#581`; Documento `DOC-PERF-2026-001`; Caso de Uso `UC-269`; ADR `0001` (Isolate Clock & DSP Pipeline), ADR `0274` (Typed DI Composition Root)
- **Autor:** Tunner QA & Release Architecture

---

## Contexto

Con el crecimiento de **Tunner Studio** hacia 32 modulos *feature-first* integrando consola DJ dual-deck, boveda multimedia con timeline multicanal, rack modular DSP, motor de partituras SMuFL y puente nativo C11 sobre FFI, surgieron cuellos de botella transversales que degradaban el tiempo de arranque, el presupuesto de frame a 60/120 FPS y el crecimiento de memoria:

1. **Arranque sobredimensionado:** `MainAppShell` creaba ansiosamente todos los ViewModels de estudio en `initState`, `IndexedStack` montaba simultaneamente las 6 pestanas desde el primer frame y varios servicios sintetizaban archivos WAV de demostracion y metrónomo sincronamente durante el boot.
2. **Duplicacion de motores nativos FFI:** Sin un traspaso uniforme desde `StudioCompositionRoot`, servicios secundarios podian abrir instancias independientes del grafo C11 o omitir la reutilizacion de `NativeAudioEngineFfi` y `NativeDspFfiBridge`.
3. **Contencion del hilo UI a 30 Hz e I/O sincrono:** Ticks periodicos de telemetria DJ y playhead de MediaVault notificaban globalmente via `ChangeNotifier.notifyListeners()`, mientras decodificaciones WAV, persistencia JSON, exportacion de stems, exportacion Alexandria y parseo de `bravura_metadata.json` bloqueaban el Isolate de interfaz.
4. **Complejidad cuadratica y estructuras no acotadas:** `DjLiveMixRecorderEntity.appendChunk` realizaba copias $O(N)$ por fragmento ($O(N^2)$ acumulado) y multiples pilas de historial carecian de limite maximo.
5. **Riesgo de flags agresivos en compilacion nativa:** El uso de `-ffast-math` sin `-fno-finite-math-only` anulaba las comprobaciones `!isfinite(...)` de seguridad numerica en `native/engine/*.c`.

---

## Decision

Se institucionaliza la arquitectura de **Presupuestos de Rendimiento, Hidratacion Perezosa y Pipeline Cero-Jank** como invariante obligatorio del repositorio, respaldado por compuertas automatizadas de CI en `test/core/performance/perf_budget_regression_suite_test.dart`:

1. **Instancia Nativa FFI y Puente DSP Unicos (`StudioCompositionRoot` + `IStudioMasterDspChain`):**
   - `StudioCompositionRoot` instancia una sola vez `NativeAudioEngineFfi`, `NativeSequencerFfi`, `NativeDspFfiBridge` y `StudioMasterDspChain` y los inyecta en todos los ViewModels (`TunerViewModel`, `DjConsoleViewModel`, `MediaVaultViewModel`, `ModularRackViewModel`) y en `TunnerOsKernel`.
   - Se define el contrato de dominio puro `IStudioMasterDspChain` para que `MainAppShell` preserve aislamiento estricto frente a `infrastructure/` (`ARCH-04`).

2. **Hidratacion Perezosa y Montaje Diferido (`MainShellContext` + `LazyIndexedStack`):**
   - `MainShellContext` expone getters perezosos para `modularRackViewModel`, `djConsoleViewModel` y `mediaVaultViewModel`, junto con accesores no hidratantes `*OrNull` para observadores pasivos.
   - `MainShellBody` emplea `LazyIndexedStack` de modo que las pestanas no visitadas devuelvan `const SizedBox.shrink()` sin montar su subarbol ni instanciar su ViewModel hasta la primera visita, conservando el `State` una vez visitadas. `MainShellBody` y `MainShellInspector` hidratan el ViewModel respectivo exactamente cuando `currentIndex` apunta a la pestana `3` o `5`.

3. **Desacoplamiento de Telemetria 30 Hz y Selectores Granulares:**
   - `DjVmTickerTelemetryController` publica snapshots `(vuA, vuB, phaseA, phaseB)` sobre `DjVmContext.telemetryNotifier` sin invocar `notifyListeners()` globales.
   - `DjVmContext.getVuLevel()` calcula RMS sobre una ventana fija de `33 ms` en $O(1)$ y retorna `0.0` sin sintetizar grooves cuando el buffer del deck esta ausente.
   - `MediaVaultViewModel` aisla la posicion del cabezal en `playheadMsNotifier` (`ValueNotifier<int>`) y `ModularStudioRackView` usa `context.select` tipado (`List<RackModuleEntity>`).
   - `StudioAudioDeviceMatrixService` reutiliza buffers `_scratchLeft`/`_scratchRight` (`Float32List` views) y aplica un throttle de `35 ms` sobre `_meterController`, mientras `TunerAudioDspController` sustituye la recreacion por frame del `Timer` de silencio por un contador discreto cada `50 ms` (`consecutiveSilenceChecks >= 7`).

4. **Descarga Asincrona a `Isolate.run` y Sintesis Diferida:**
   - Se trasladan a `Isolate.run` (con parametro `runInIsolate = true` inyectable sin usar `FLUTTER_TEST` en `lib/`): `StudioWorkspaceSeedProvider.buildSeedBinaryFiles`, `DjDeckAudioService._ensureDemoGrooveLoaded`, `NativeStudioAudioChannel._decodeWavIntoRam`, `UniversalMediaIoService.importBytes`, `UniversalScoreImporterService._transcribeAudioOffMainThread`, `MediaVaultViewModel` (`persistCatalogToDisk` y `_restoreCatalogFromDisk`, devolviendo entidades completas con `pcmSamples` preservados), `ScoreEditorController.exportStemsAndMidi` y `BravuraFontLoader._loadMetadataInternal`.
   - `DjDeckAudioService` sincroniza cargas en curso (`_pendingLoadA`/`_pendingLoadB`) antes de iniciar reproduccion en `playDeck`.

5. **Complejidad $O(1)$, Caches Acotados y Toolchain C99/C11 Seguro:**
   - `DjLiveMixRecorderEntity.appendChunk` opera en $O(1)$ amortizado sobre almacenamiento interno privado `_chunks` con vista inmutable en `recordedChunks`.
   - Se establecen cotas explicitas: `MainShellContext.maxTerminalHistoryEntries = 500`, `ScoreUndoRedoHistory.maxHistoryLength = 50` (undo y redo), `TunerVmContext.maxMeasureHistoryEntries = 256` y `TunerVmContext.maxSessionHistoryEntries = 50`.
   - `MediaAssetEntity.pcmSamples` adopta `Float32List` deduplicado junto con retorno directo en `TimelineMixdownIsolateHelper` cuando la frecuencia coincide y liberacion `_lastRawBytes = null` en `NativeStudioAudioChannel`.
   - `hook/build.dart` compila librerias nativas no-Windows con `-O3 -ffast-math -fno-finite-math-only -fomit-frame-pointer` y `assets/fonts/bravura_metadata.json` se mantiene minificado.

---

## Consecuencias

### Positivas
- **Arranque liviano y determinista:** El arranque en Tab 0 evita instanciar ViewModels secundarios, construir pestanas ocultas o sintetizar buffers WAV innecesarios en el hilo principal.
- **Cero-Jank a 60/120 FPS durante reproduccion:** La telemetria DJ, el playhead de boveda y el renderizado SMuFL dejan de provocar reconstrucciones completas del arbol de widgets.
- **Escalabilidad en sesiones largas:** Grabar 10,000 fragmentos en `DjLiveMixRecorderEntity` se ejecuta en tiempo lineal $O(N)$ total ($O(1)$ por fragmento) sin degradacion progresiva ni fugas de historial.
- **Seguridad numerica nativa:** `-fno-finite-math-only` conserva activas las guardas `!isfinite(...)` en C11 sin renunciar a optimizaciones `-O3` y vectorizacion.

### Negativas y Trade-offs
- **Mayor disciplina en la gestion del ciclo de vida:** Los accesores `*OrNull` y la propiedad (`owns*Vm`) deben verificarse antes de suscribir o liberar ViewModels para evitar instanciaciones accidentales o dobles `dispose()`.
- **Serializacion entre Isolates en tests con `FakeAsync`:** Los servicios con `Isolate.run` exponen banderas inyectables `runInIsolate` que las pruebas sincronas de widgets deben configurar explicitamente en `false` durante su ciclo de vida de test.

---

## Alternativas Consideradas

### Alternativa 1: Mantener `IndexedStack` estandar y precargar todos los ViewModels en `main()`
- **Descripcion:** Conservar el montaje simultaneo de las 6 pestanas y la creacion ansiosa de todos los controladores al iniciar.
- **Motivo de rechazo:** Penaliza memoria inicial, dispara decodificaciones/inicializaciones de subsistemas no solicitados por el usuario y rompe el presupuesto de primer frame en dispositivos de gama media.

### Alternativa 2: Desactivar optimizaciones matematicas (`-O2` sin flags vectoriales) o ignorar `-Wnan-infinity-disabled`
- **Descripcion:** Usar solo `-O2` o aceptar `-ffast-math` completo en C99/C11.
- **Motivo de rechazo:** `-O2` cede rendimiento SIMD en DSP de tiempo real, mientras `-ffast-math` sin `-fno-finite-math-only` elimina por optimizacion las guardas `!isfinite` del motor de audio nativo, exponiendo la salida a propagacion de `NaN`/`Inf`.

### Alternativa 3: Mantener `appendChunk` con copia defensiva completa usando `List.from` en cada tick
- **Descripcion:** Clonar toda la lista de chunks en cada bloque de `33 ms` para inmutabilidad estricta por copia.
- **Motivo de rechazo:** Produce comportamiento cuadratico $O(N^2)$ incompatible con sesiones DJ en vivo de varios minutos de duracion.

---

## Verificacion y Criterios de Aceptacion

1. `test/core/performance/perf_budget_regression_suite_test.dart` valida al 100% los presupuestos de `DjLiveMixRecorderEntity.appendChunk` ($10\,000$ chunks), `DjVmContext.getVuLevel()` $O(1)$ sin sintesis, `LazyIndexedStack` y `StudioCompositionRoot`.
2. `flutter analyze --no-pub` reporta `0` errores, `0` advertencias y `0` infos.
3. `test/core/architecture/` valida `0` violaciones `ARCH-04`, `0` ciclos SCC (`ARCH-07`), `0` referencias `FLUTTER_TEST` en `lib/` y cumplimiento `<= 700 LOC` (`ARCH-10`).
4. Todas las suites de `app`, `navigation`, `modular_rack`, `media_vault`, `dj_console`, `sheet_music`, `practice_recorder`, `workspaces`, `tuner` y `core/audio` pasan al 100%.
