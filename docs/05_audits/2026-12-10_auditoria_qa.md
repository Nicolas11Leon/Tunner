# Auditoría técnica de Tunner y orden de estabilización

**DOC-AUDIT-2026-003 · En revisión · Global · 10 de diciembre de 2026 · Codex / revisión del mantenedor**

## Resumen ejecutivo

El commit `4ce967ee` de `qa` produce el APK Android, el ejecutable Linux y la biblioteca DSP en CI. Las integraciones Linux de arranque, despacho MCP y conversión MusicXML/MIDI pasan. El servidor MCP independiente falla durante la compilación, tres particiones de pruebas fallan, la cuarta aparece cancelada y la comprobación global de calidad queda omitida. El análisis estático local pasa (`flutter analyze --no-pub`, 79,4 s). Publicar esta revisión documental no acredita el cierre de la fase. [Ejecución del commit auditado](https://github.com/Nicolas11Leon/Tunner/actions/runs/48244372702)

## Alcance y método

El inventario de Git incluye 755 fuentes Dart en lib y 441 archivos de prueba en test. Contrastamos las reglas del proyecto, casos de uso, backlog, CI y registros del mismo SHA con pruebas locales. El resultado de noviembre pertenece a otra revisión. Los números de cobertura anteriores requieren una nueva medición completa. Las comprobaciones locales se hicieron en Linux. Quedan pendientes pruebas físicas de micrófono, escucha, latencia extremo a extremo, consumo de batería, instalación en dispositivos y fluidez a 120 Hz.

## Comportamientos comprobados

- La integración MusicXML/MIDI comprueba cuatro notas, sus alturas MIDI 60/62/64/65, la estructura básica del MIDI y la reimportación del XML. Este resultado cubre esa pieza concreta.
- En Linux recompilamos `native/dsp` con CMake y GCC 13.3. Invocamos la biblioteca desde ctypes con cinco muestras para ejercitar el resto fuera de un bloque de cuatro. Ganancia 0,5, suma de vectores y autocorrelación devolvieron los resultados exactos. Para [1,2,3,4,5], los primeros tres retardos dieron 55, 40, 26.
- El servidor en el proceso de pruebas resuelve prompts de composición. CI también verifica inicialización del motor miniaudio, lectura de medidores y limpieza selectiva de temporales de preferencias. El resultado del ejecutable independiente se detalla abajo.

## Fallos y consecuencias

| Prioridad | Evidencia | Consecuencia y decisión |
|---|---|---|
| P0 | El compilador AOT sigue la ruta headless_composition_root → studio_audio_device_matrix_service → native_studio_audio_engine → studio_audio_channel → audioplayers → dart:ui. | El servidor por terminal no se puede construir desde este SHA. Inyectar el adaptador de audio apropiado desde cada punto de entrada. |
| P0 | El test de captura sin dispositivo espera isError=true al iniciar y obtiene false, localmente y en CI. | Un cliente puede interpretar que está grabando. Comprobar el resultado de apertura real antes de confirmar el estado. |
| P1 | El test local de SynthDroneMcpModule devuelve un error al exportar stems. El diagnóstico de SendPort identifica un Future alcanzable desde StudioMasterCaptureService. CI falla también al exportar una partitura multipista. | La exportación puede abortar. Pasar al isolate datos de render y reconstruir allí los colaboradores necesarios. |
| P1 | El binario AOT disponible localmente informa 17 módulos frente a los 23 esperados por las fuentes. | Contrato distinto entre artefacto y código. Repetir con un ejecutable recién construido una vez resuelto el bloqueo AOT. |
| P1 | En CI fallan las pruebas del estado REC, persistencia de parámetros de master y telemetría del terminal. | Revisar fuente de verdad y transiciones grabando/detenido antes de cambiar expectativas. Las pruebas por sí solas no determinan qué ocurre en el dispositivo físico. |
| P1 | El control estático de asignaciones de miniaudio falla en la línea 44 del test. | Inspeccionar la ruta alcanzable desde el callback y medir asignaciones y subdesbordamientos durante reproducción antes de atribuir cortes audibles. |
| P1 | Fallan tres controles del grafo. El dominio de patchbay importa un adaptador FFI y la matriz de infraestructura. El reloj del núcleo importa el secuenciador de una feature. | Priorizar ARCH-01 a ARCH-04. Validar que desaparezcan las aristas y ciclos sin ampliar excepciones. |

## Precisión musical y rendimiento

El corpus de transcripción empareja ataques por tiempo con tolerancia de 65 ms, pero compara frecuencias por índice. Una detección espuria intermedia puede desplazar todos los índices restantes. Conservar las parejas temporales y probar explícitamente una inserción y una omisión. El corpus del afinador usa una lista de exclusiones para desviaciones conocidas mayores de un cent con ruido. Informar cuántas combinaciones se ejecutan, se omiten y fallan por registro y frecuencia de muestreo.

La captura PCM16 mono parte de 1024 muestras a 44,1 kHz y solicita 2048 bytes por bloque. Un bloque de ese tamaño representa 23,22 ms (1024/44100 s). Es una duración nominal de la configuración inicial. La latencia real depende además del tamaño entregado por el backend, ventana de análisis y presentación. Medir por separado el tiempo de llenar ventana, el cálculo y el siguiente frame en hardware.

## Backlog consolidado

El [backlog maestro actual](../01_implementation_plans/BACKLOG_MAESTRO_206_ISSUES_TUNNER.md) contiene 206 issues de GitHub distribuidos en diez épicas. En el corte del 10 de diciembre había 205 issues abiertos; el issue DSP-18-FU (#911) se añadió el 13 de diciembre como follow-up del trabajo de callback ya completado. Esta auditoría propone además seis historias locales de reparación y validación, separadas del conteo de issues. Los identificadores AUD de esta tabla son locales al documento. P0 bloquea la entrega o induce una confirmación falsa, P1 afecta un flujo principal y P2 mejora la validación. Los puntos son dificultad relativa.

| Épica | Historia | Prioridad | Puntos | Criterio de aceptación |
|---|---|---|---:|---|
| Arquitectura | AUD-01. Como integrador, quiero arrancar el servidor MCP desde una terminal en una instalación limpia. | P0 | 8 | El job AOT compila el SHA y ese mismo binario completa initialize, tools/list y cierre por EOF. Coordinar con ARCH-01. |
| Motor de audio | AUD-02. Como músico, quiero que REC confirme la captura solo después de abrir una entrada válida. | P0 | 5 | Sin dispositivo, start devuelve error y no anuncia archivo. Con dispositivo válido, stop finaliza un WAV reproducible. |
| Bóveda y exportación | AUD-03. Como compositor, quiero exportar stems mientras mi sesión está abierta. | P1 | 5 | Exportar una partitura a dos pistas produce archivos con los instrumentos esperados y conserva el estado de la sesión. Pasa la prueba de isolate. |
| QA y MCP | AUD-04. Como mantenedor, quiero saber si el ejecutable bajo prueba corresponde a la revisión que voy a distribuir. | P1 | 3 | El E2E registra SHA y conteo de módulos del binario recién generado y detecta un artefacto anterior. Depende de AUD-01. |
| Afinador y transcripción | AUD-05. Como docente, quiero que una nota espuria penalice el ataque correspondiente y preserve la evaluación de las notas posteriores. | P1 | 3 | Un fixture con una inserción y otro con una omisión conservan las correspondencias posteriores y reportan el falso positivo o negativo. |
| UX y rendimiento | AUD-06. Como instrumentista, quiero conocer el retardo real del perfil de captura que uso en directo. | P2 | 5 | La ficha de QA informa p50 y p95 de captura a pantalla, dispositivo, tamaño de bloque efectivo, frecuencia y método de medida para dos perfiles. |

**Orden de trabajo.** Atender AUD-01 y AUD-02 primero. AUD-03 puede progresar de forma independiente. Después verificar AUD-04, el callback DSP y las pruebas de arquitectura. Cerrar la fase cuando las cuatro particiones, el binario AOT, integración y cobertura pasen en el mismo SHA y se documenten las mediciones de hardware. QA-03 ya tiene infraestructura Xvfb, QA-12 ya dispone de compilación en el flujo de release y QA-18 ya cuenta con CONTRIBUTING.md. En esas historias procede comprobar los escenarios que faltan antes de implementar.

## Evidencia por módulo

La tabla resume las líneas de pruebas individuales aprobadas y fallidas de las tres particiones fallidas con registros descargados. Un módulo puede aparecer en varias particiones. Se conserva un ejemplo por módulo para identificar el comportamiento cubierto. Las cifras corresponden a ese subconjunto de CI y no representan cobertura de líneas.

| Módulo | Pasan | Fallan | Ejemplo registrado |
|---|---:|---:|---|
| app/headless_composition_root_test.dart | 3 | 0 | PosixFileGateway resolves documents/temp directories and saves exported bytes safely |
| app/studio_composition_root_test.dart | 4 | 0 | StudioCompositionRoot & Isolated Services Tests (Ola 3) StudioCompositionRoot wires shared audioMatrixService and IPlatformFileGateway into TunerViewModel |
| app/us_8_3_composition_root_and_persistence_test.dart | 5 | 0 | US-8.3: StudioCompositionRoot, OLED Persistence & Tmp Cleanup StudioCompositionRoot reuses single fileSystemRepository and AudioSynthesizerService across ViewModels |
| core/architecture | 30 | 3 | Repository Import Graph Architecture Gate (ARCH-07) feature-level and module-level graphs introduce zero new Tarjan SCC cycles (ARCH-02 allowlist) (failed) |
| core/audio | 137 | 3 | StudioMasterMeterMiniPillWidget Tests renders REC badge when isMasterRecording is active (failed) |
| core/ci | 7 | 0 | A2-US-0.4 CI Multiplatform & Coverage Gate Contract .gitignore ignora coverage/ y no hay coverage/lcov.info rastreado en git |
| core/concurrency | 3 | 0 | B4: IHeavyComputeRunner IsolateHeavyComputeRunner mantiene vivo el event loop (L >= 0.5) mientras que el ejecutor en linea lo bloquea (L &lt; 0.2) |
| core/design_system | 55 | 0 | Studio Atoms and Molecules Unit Tests StudioIcon renders technical glyphs without exceptions |
| core/docking | 4 | 0 | StudioDockLayoutEntity Unit Tests defaultLayout initializes center panel and empty side zones |
| core/docs | 3 | 0 | A2-US-2.6: Veracidad de Documentación, Métricas y Decisiones D-6 DOC-01: El script tool/generate_doc_metrics.dart existe y cuenta métricas reales |
| core/domain | 40 | 0 | A2-US-3.4 Defect Reproduction & PPQ 960 Timing Core Canonical ppq = 960 is divisible by 2,3,4,5,6,8,10,12,15,16,32 |
| core/drag_drop | 51 | 0 | StudioDragSessionController follows deterministic state machine idle -> dragging -> hoveringTarget -> resolving -> committed -> idle |
| core/dsl | 31 | 0 | TunnerDslInterpreter Tests static note and frequency calculations are acoustically precise |
| core/file_system | 22 | 0 | US-FS-01 StudioFileType taxonomy & extension extraction fromFileName clasifica extensiones de audio soportadas como audioWav (case-insensitive) |
| core/packaging | 13 | 0 | TunnerProjectManifestEntity Unit Tests JSON serialization and deserialization preserves all metadata accurately |
| core/performance | 16 | 0 | A2-US-1.7 Heavy Compute Isolate Offload & Caching SYN-36: Sf2Parser decodes aligned and odd-aligned samples bit-exactly under 16ms and SoundFontSynthesizerService.loadSoundFontFromBytesAsync runs in Isolate |
| core/security | 31 | 0 | A2-US-0.10 Security Hardening: Decompression Limits, Confinement & Read Caps SEC-02: PdfScoreParser chunked zlib bomb protection aborts during chunked inflation when single FlateDecode stream exceeds per-stream cap |
| core/terminal | 42 | 1 | TunnerOsKernel Unit Tests dsp status reports real full-duplex audio telemetry from matrix (failed) |
| core/theme | 15 | 0 | TunnerThemePalette - Domain & Presets Tests All 7 curated presets are defined with valid IDs and contrast tokens |
| features/acoustic_lab | 1 | 0 | HarmonicSpectrogramModal Widget Tests Renders 8 harmonic bars, spectral centroid and THD cards |
| features/architecture | 5 | 0 | Wave 5 Clean Architecture & DIP Hardening Tests SongDecomposerService and DefaultSongDecomposerService satisfy ISongDecomposerService contract |
| features/audio_synthesizer | 82 | 2 | A2-US-4.6 MCP Export Respects Real Part Instruments SynthDroneMcpModule exports FullSongScore stems and WAV using real TinySoundFont GM programs and pan without mutating live service (failed) |
| features/chord_analyzer | 22 | 0 | A2-US-3.7 Chord Recognizer Expanded Vocabulary & Inversions Tests Enhanced chord qualities and interval mappings |
| features/clock | 4 | 0 | StudioMasterClockService Immediate Beat 1 & Transport Hardening Beat 1 and downbeat are emitted immediately upon starting transport |
| features/customization | 6 | 0 | A2-US-2.1: DSP, FPS and Precision Settings Tests centsPrecision correctly configures formatCents decimal places |
| features/dj_console | 163 | 0 | A2-US-1.14 (Issue #323): DJ Lifecycle and Injected Dependencies Tests SYN-23: DjConsoleViewModel created via StudioCompositionRoot uses real injected services |
| features/drone | 5 | 0 | Harmonic Drone UI Tests HarmonicDroneModal renders controls, note chips, sliders and toggles |
| features/dsl | 2 | 0 | A2-US-5.9 DSL Validated, Expanded and Compilable Tests semantic validation rejects negative durations, zero denominators, and invalid pitches without silent fallbacks |
| features/ear_training | 8 | 0 | US-6.3: TaskCatalogIndex inicializa 17 tareas en notStarted/none con TaskSteps reales |
| features/exercise_generator | 5 | 0 | AlgorithmicExerciseGenerator Tests Generates valid C Major scale with exact notes and balanced measures |
| features/guided_lessons | 36 | 0 | GuidedLessonEntity & CuratedLessons Domain Tests CuratedGuidedLessons contains all 4 canonical lessons with valid steps |
| features/harmonic_tutor | 10 | 0 | HarmonicTutorModal UI & Interaction Tests Renders all initial widgets, gauge, drone button and simulation tools |
| features/instrument | 62 | 0 | GuitarStudioEngine Pure Dart all standard chords have 6 frets and resolve to valid frequencies |
| features/media_vault | 18 | 0 | CanonicalWavCodec & UniversalMediaIoService Tests CanonicalWavCodec roundtrips 16-bit mono WAV cleanly |
| features/metronome | 14 | 0 | TapTempoEngine Domain Tests Initial tap sets tapCount to 1 and isCalibrated to false |
| features/mixer | 10 | 0 | MixerConsoleEntity extended mutations copyWithTrackPan updates target track and clamps to [-1.0, 1.0] |
| features/modular_rack | 69 | 0 | PortPermissionBroker - Connection Authorization authorizes valid connection between different modules and matching signal type |
| features/navigation | 63 | 0 | A2-US-1.2 MainAppShell selective rebuilds, static shortcuts & bind MainAppShell executes &lt;= 1 build during 1s of continuous synthetic audio and reuses static Shortcuts and instance Actions |
| features/notation | 10 | 0 | Wave C Regression Suite ScoreEditorOperations preserves tail when splitting a whole note and marks rests |
| features/pedagogy | 24 | 0 | DND-US-7.1 Pedagogy Suite Drag & Drop Tests GuidedLessonsModal accepts scoreFile and alexandriaSong to start step-by-step lesson |
| features/pedagogy_profiles | 11 | 0 | LearnerProfileEntity Domain Tests Factory presets define accurate pedagogical attributes |
| features/pedagogy_report | 9 | 0 | US-6.2: currentPedagogicalSessionData no fabrica datos sinteticos sin sesiones previas |
| features/persistence | 15 | 0 | UserSettings & Model Persistence Resilience Tests (Ola 1) AppUserSettingsEntity.toMap() retains the 50 MOST RECENT sessions |
| features/practice_evaluator | 13 | 0 | PracticeEvaluatorService Domain & Data Tests Exact match with 0 cents deviation yields 100 pitchScore and isHit |
| features/practice_recorder | 26 | 0 | MultiTrackSessionEntity & PracticeTakeEntity Domain Tests serializes and deserializes MultiTrackSessionEntity cleanly |
| features/project_format | 7 | 0 | A2-US-8.5 Versioned Project & Platform Dirs Tests 1. Explicit schemaVersion migration (v1 -> v2) preserves compatibility |
| features/score_editor | 22 | 0 | ScoreEditorModal Widget Tests Renders header, duration chips, note selector and export buttons |
| features/sheet_music | 57 | 0 | A2-US-3.9: Score Playback Voices, Ties and Canonical Codec Tests 1. Resolucion de altura canonica (Cb4 -> 59, B#3 -> 60) |
| features/song_library | 30 | 0 | Minus-One ViewModel Integration toggleMinusOneMode activates and mutes active user track |
| features/transcription | 34 | 0 | A2-US-7.3: Long File Isolate, FIR Filter, and A4Ref Propagation Tests 1. Long audio file is analyzed with fixed hop without skipping 75% of frames (no maxAnalysisFrames truncation) |
| features/tuner | 158 | 0 | A2-US-1.1 AcousticTelemetryBus & Zero-Notify Audio Callbacks 43 audio hops over 1 simulated second cause 0 rebuilds on context.watch&lt;TunerViewModel>() while coalescing channel updates per vsync |
| features/universal_importer | 81 | 0 | A2-US-5.2: Exportador MusicXML 4.0 Valido contra XSD Emite tie start/stop y tied start/stop en ligaduras intra-compas, inter-compas y encadenadas |
| features/vocal_autotune | 38 | 0 | A2-US-7.5 TD-PSOLA No Subharmonics & Fractional Pitch Marks Tests Shift 220.0 Hz by -3 semitones is within ±10 cents and has no subharmonic peak in 87-117 Hz |
| features/workspaces | 30 | 0 | Aprender (LearningPracticeWorkspaceView) muta bpm y el texto visible cambia |
| golden_acoustic/chord_truth_corpus_test.dart | 3 | 0 | A2-US-1.5 Defect Reproduction & Chord Truth Corpus (DSP-07, UI-03, DSP-22) Defect reproduction: C major with >= 4096 samples yields C major (not C#dim) and works at 48 kHz in DSP Isolate |
| golden_acoustic/pitch_truth_corpus_test.dart | 1310 | 0 | MPM Pitch Truth Corpus @ 44100Hz (window=4096) pureSine A0 (27.50 Hz) |
| golden_acoustic/wav_signal_inspector_test.dart | 6 | 0 | WavSignalInspector approves clean 16-bit PCM sine WAV without clicks, DC, or noise |
| golden_notation/notation_roundtrip_corpus_test.dart | 72 | 0 | Corpus MusicXML -> Score -> MusicXML (30 piezas) P01 Escala Sol Mayor |
| integration/universal_drag_drop_e2e_test.dart | 2 | 0 | DND-US-8.2 (#527) Universal Drag & Drop E2E QA Suite Left source -> Spring-Loaded Tab (450ms) -> DropZone -> Router -> Undo/Redo |
| mcp/a2_us_2_5_truthful_headless_mcp_test.dart | 8 | 1 | MCP-15: Sin datos fabricados ni dispositivos o archivos ficticios tunner_audio_master_capture devuelve isError: true en headless sin reportar archivo inexistente (failed) |
| mcp/a2_us_6_3_score_session_undo_redo_test.dart | 3 | 0 | A2-US-6.3 (#361) Central ScoreSession Multi-Score & Unified Undo/Redo manages multiple scores indexed by scoreId and records setActiveScore transitions in unified undo/redo |
| mcp/a2_us_6_4_strict_validation_test.dart | 5 | 0 | A2-US-6.4 (#362): Strict Validation & No Silent Fallbacks rejects invalid pitches like "XYZ" without silent fallback to C4 |
| mcp/a2_us_6_5_composition_toolset_test.dart | 4 | 0 | A2-US-6.5 (#363): Composition Toolset & Ergonomic Tools composition toolset drastically reduces tools/list vs all and exposes ergonomic tools |
| mcp/a2_us_6_7_query_validate_render_async_test.dart | 3 | 0 | A2-US-6.7 (#365): Consulta, validación musical y render asíncrono 1. tunner_score_query paginated with json_compact, abc, roman_analysis |
| mcp/a2_us_6_8_play_stop_ipc_gui_sync_test.dart | 3 | 0 | A2-US-6.8: tunner_play/stop & authenticated IPC GUI sync tunner_play and tunner_stop drive the real ScorePlaybackCoordinator without silent mocks |
| mcp/a2_us_6_9_composition_prompts_test.dart | 3 | 0 | A2-US-6.9 Composition Workflow MCP Prompts E2E registers 44 prompts in total and exposes the 3 composition prompts |
| mcp/e2e | 3 | 0 | Tunner MCP Server E2E registers all 17 modules via TunnerMcpBootstrap with zero collisions |
| mcp/modules | 38 | 0 | registers exact counts of Resources, Tools, and Prompts without collisions |
| mcp/protocol | 22 | 0 | A2-US-1.13 MCP Concurrency, Cancellation, Progress & Resource Caps MCP-03: McpStdioTransport dispatches concurrently so ping responds in &lt; 50 ms while heavy Isolate WAV synthesis or slow job is in flight |
| widget_test.dart | 1 | 0 | App smoke test initializes FluteTunerApp |

## Reproducción y fuentes

Ejecutar desde la raíz con el SDK de CI (Flutter 3.41.9), dependencias del lockfile y biblioteca nativa compilada.

```bash
flutter pub get --enforce-lockfile
bash scripts/build_native_dsp.sh
flutter analyze --no-pub
flutter test --no-pub test/mcp/a2_us_2_5_truthful_headless_mcp_test.dart test/mcp/modules/mcp_synth_dsp_modules_test.dart
bash scripts/build_mcp_cli.sh
flutter test --no-pub
```

[Registro AOT](https://github.com/Nicolas11Leon/Tunner/actions/runs/48244372702/job/148099132033) · [Arquitectura y REC](https://github.com/Nicolas11Leon/Tunner/actions/runs/48244372702/job/148099132138) · [Motor y MCP](https://github.com/Nicolas11Leon/Tunner/actions/runs/48244372702/job/148099132149) · [Master y telemetría](https://github.com/Nicolas11Leon/Tunner/actions/runs/48244372702/job/148099132088) · [Corpus de transcripción](../../test/features/transcription/a2_us_7_6_acoustic_validation_corpus_test.dart) · [Corpus de afinación](../../test/golden_acoustic/pitch_truth_corpus_test.dart) · [Captura PCM](../../lib/core/audio/infrastructure/studio_audio_input_engine.dart)
