# Especificación técnica — Módulos MCP de Tunner

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-06-2026-01`
- **Título Oficial:** Catálogo técnico de módulos MCP y primitivas registradas
- **Estado:** Review
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Tunner maintainers
- **Snapshot de código:** `20712de1` (rama `qa` al generar el inventario)

## 1. Resumen Ejecutivo

Tunner MCP es una interfaz local headless del monolito modular. `TunnerMcpBootstrap` compone módulos Dart sobre `TunnerHeadlessFacade`; `McpRegistry` publica sus tools, resources y prompts por JSON-RPC. La especificación cubre el perfil completo y enumera las primitivas extraídas de descriptores de runtime, junto con las rutas fuente de cada módulo.

El perfil completo contiene **23 módulos, 192 herramientas, 78 recursos y 44 prompts**. Estos números se obtuvieron levantando el servidor en modo headless y registrando cada módulo de forma aislada; los descriptores globales agregan además una herramienta y un recurso de diagnóstico del servidor.

## 2. Contexto y Justificación

### 2.1 Problema

Las especificaciones existentes cubrían solo algunos módulos. La lista de módulos y primitivas cambia con el código; un catálogo incompleto puede inducir a clientes o mantenedores a invocar herramientas inexistentes o a asumir capacidades que no están registradas.

### 2.2 Compatibilidad MCP

El dispatcher del snapshot negocia `2025-06-18`, `2025-03-26` y `2024-11-05`; su valor por defecto es `2025-03-26` y aplica el handshake `initialize` seguido por `notifications/initialized`. A la fecha del snapshot, la especificación oficial de MCP tiene una revisión estable `2026-07-28`, con ciclo stateless y cambios incompatibles de lifecycle. Tunner todavía no la anuncia; esta especificación documenta el estado implementado y deja explícita la brecha para una tarea de migración separada. [Revisión MCP 2026-07-28](https://blog.modelcontextprotocol.io/posts/2026-07-28/).

## 3. Especificación Funcional

- **REQ-01:** El perfil `all` registra los 23 módulos listados en esta especificación.
- **REQ-02:** El runtime global publica 192 tools, 78 resources y 44 prompts para el snapshot indicado.
- **REQ-03:** `tools/list`, `resources/list` y `prompts/list` son la fuente viva de descriptores; este documento es un snapshot versionado.
- **REQ-04:** El perfil `composition` registra solo composición enfocada de notation, project library e importers/OMR, junto con las primitivas base de servidor.
- **REQ-05:** Las operaciones de archivos deben conservar los límites de workspace de `WorkspacePathGuard`.

### 3.1 Errores y Casos de Borde

- Solicitudes ordinarias antes del handshake se rechazan con error JSON-RPC.
- Métodos desconocidos producen `methodNotFound`; parámetros inválidos y validación de schemas producen `invalidParams`.
- Registros duplicados de módulo, herramienta o URI fallan explícitamente en `McpRegistry`.
- La lectura de un resource puede fallar si la URI no está registrada; los tools pueden retornar un error de dominio con `isError=true`.
- El perfil `composition` es un subset; clientes no deben asumir que publica todas las herramientas del perfil `all`.

## 4. Diseño Técnico y Arquitectura

### 4.1 Composition root y capas

`bin/tunner_mcp_server.dart` crea la raíz de workspace, `TunnerHeadlessFacade`, `TunnerMcpBootstrap`, `McpRegistry`, `McpDispatcher` y `McpStdioTransport`. Cada feature module registra descriptores y delega su handler al contexto/handler del módulo y a contratos de dominio. La UI Flutter no participa en el ciclo de request MCP; cuando se habilita, el puente IPC local conecta el servidor headless con el shell.

`TunnerMcpBootstrap.registerCoreServerPrimitives` agrega `tunner_server_health` y `tunner://server/status`. El perfil `all` agrega los 23 módulos; `composition` usa entrypoints enfocados de `notation_editor`, `project_library` e `importers_omr`.

### 4.2 Métodos, transporte y lifecycle

El dispatcher implementa `initialize`, `notifications/initialized`, `notifications/cancelled`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/read`, `prompts/list` y `prompts/get`. `McpStdioTransport` usa stdin/stdout; logs se emiten por stderr. El CLI admite `--workspace`, `--headless-only`, `--toolset=all|default|composition`, `--ipc-port` y `--ipc-token`.

### 4.3 Validación y seguridad

`McpRegistry` rechaza IDs vacíos/duplicados y valida argumentos frente al JSON Schema registrado (propiedades, tipos, enums y límites numéricos). `WorkspacePathGuard` resuelve el directorio base y valida paths relativos antes de lecturas/escrituras; un escape de raíz se representa como error de seguridad. Los tools son operaciones con efectos: revisar su descripción y schema antes de llamarlos. El servidor no depende de servicios remotos para DSP o procesamiento musical.

### 4.4 Snapshot de composición

| Superficie | Conteo | Procedencia |
|---|---:|---|
| Feature modules | 23 | `TunnerMcpBootstrap.buildDefaultModules` |
| Tools | 192 | `tools/list` global |
| Resources | 78 | `resources/list` global |
| Prompts | 44 | `prompts/list` global |

El inventario por módulo siguiente lista únicamente primitivas registradas por esa instancia; las filas incluyen el nombre wire, descripción y schema/argumentos publicados.

### 4.5 Primitivas base del servidor

| Tipo | Nombre/URI | Descripción |
|---|---|---|
| Tool | `tunner_server_health` | Health, uptime, workspace y conteos de primitivas cargadas. |
| Resource | `tunner://server/status` | Snapshot JSON del servidor, raíz del workspace, módulos y capacidades. |

## 5.1 Módulo `core_audio`

Matriz de dispositivos, reloj maestro, DSP, captura estéreo y patchbay de canales.

**Fuente:** [`lib/mcp/modules/core_audio_mcp_module.dart`](../../lib/mcp/modules/core_audio_mcp_module.dart)  
**Primitivas:** 16 tools, 5 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_audio_set_master_gain` | Sets the master bus gain in linear scale (0.0..1.5) or decibels (-60.0..3.5). | <code>{"type":"object","properties":{"gainLinear":{"type":"number","minimum":0.0,"maximum":1.5},"gainDb":{"type":"number","minimum":-60.0,"maximum":3.5}}}</code> |
| `tunner_audio_toggle_master_control` | Toggles a master hardware console switch: mute, dim, mono, eq_bypass, or comp_bypass. | <code>{"type":"object","required":["control"],"properties":{"control":{"type":"string","enum":["mute","dim","mono","eq_bypass","comp_bypass"]}}}</code> |
| `tunner_audio_configure_eq` | Configures the 3-band master equalizer gains in dB (-12.0..12.0). | <code>{"type":"object","properties":{"lowDb":{"type":"number","minimum":-12.0,"maximum":12.0},"midDb":{"type":"number","minimum":-12.0,"maximum":12.0},"highDb":{"type":"number","minimum":-12.0,"maximum":12.0}}}</code> |
| `tunner_audio_configure_compressor` | Configures master bus dynamics compressor threshold (-30.0..0.0 dB) and ratio (1.0..20.0). | <code>{"type":"object","properties":{"thresholdDb":{"type":"number","minimum":-30.0,"maximum":0.0},"ratio":{"type":"number","minimum":1.0,"maximum":20.0}}}</code> |
| `tunner_audio_select_device` | Selects an active audio input or output hardware device. | <code>{"type":"object","required":["direction","deviceId"],"properties":{"direction":{"type":"string","enum":["input","output"]},"deviceId":{"type":"string"}}}</code> |
| `tunner_audio_set_buffer_size` | Sets the audio buffer size in samples (128, 256, 512, or 1024) and returns resulting theoretical latency. | <code>{"type":"object","required":["bufferSize"],"properties":{"bufferSize":{"type":"integer","enum":[128,256,512,1024]}}}</code> |
| `tunner_audio_route_channel` | Routes a logical audio channel to a destination bus (master, cue, or mute). | <code>{"type":"object","required":["channelId","destinationBus"],"properties":{"channelId":{"type":"string"},"destinationBus":{"type":"string","enum":["master","cue","mute"]}}}</code> |
| `tunner_audio_master_capture` | Starts or stops master bus audio capture to a WAV destination inside the workspace sandbox. | <code>{"type":"object","required":["action"],"properties":{"action":{"type":"string","enum":["start","stop"]},"destinationPath":{"type":"string"}}}</code> |
| `tunner_clock_control` | Controls the Studio Master Clock transport (play, pause, stop, toggle, tap), BPM (20..300), and time signature meter. | <code>{"type":"object","properties":{"action":{"type":"string","enum":["play","pause","stop","toggle","tap"]},"bpm":{"type":"number","minimum":20.0,"maximum":300.0},"numerator":{"type":"integer","minimum":1,"maximum":16},"denominator":{"type":"integer","minimum":1,"maximum":16}}}</code> |
| `tunner_dsp_benchmark` | Runs a deterministic throughput benchmark on the active SIMD/FFI or Pure Dart DSP chain. | <code>{"type":"object","properties":{"iterations":{"type":"integer","minimum":1,"maximum":5000,"default":100},"blockSize":{"type":"integer","minimum":128,"maximum":16384,"default":2048}}}</code> |
| `tunner_dsp_configure_reverb` | Configures Schroeder-Moorer algorithmic stereo reverb parameters (0.0..1.0). | <code>{"type":"object","properties":{"roomSize":{"type":"number","minimum":0.0,"maximum":1.0},"damping":{"type":"number","minimum":0.0,"maximum":1.0},"wetMix":{"type":"number","minimum":0.0,"maximum":1.0},"dryMix":{"type":"number","minimum":0.0,"maximum":1.0},"width":{"type":"number","minimum":0.0,"maximum":1.0}}}</code> |
| `tunner_dsp_configure_binaural` | Configures 3D Woodworth ITD/ILD binaural spatialization coordinates. | <code>{"type":"object","properties":{"azimuthDegrees":{"type":"number","minimum":-180.0,"maximum":180.0},"elevationDegrees":{"type":"number","minimum":-90.0,"maximum":90.0},"distanceMeters":{"type":"number","exclusiveMinimum":0.0}}}</code> |
| `tunner_dsp_render_ir_convolution` | Renders offline stereo IR convolution in a background Isolate from a workspace WAV file and either an IR WAV file or synthetic RT60. | <code>{"type":"object","required":["inputWavPath","outputWavPath"],"properties":{"inputWavPath":{"type":"string"},"irWavPath":{"type":"string"},"syntheticRt60":{"type":"number","minimum":0.05,"maximum":10.0},"outputWavPath":{"type":"string"},"normalize":{"type":"boolean","default":true}}}</code> |
| `tunner_patchbay_manage_channel` | Creates, renames, removes, sets gain, or toggles mute on a modular patchbay channel bus. | <code>{"type":"object","required":["action"],"properties":{"action":{"type":"string","enum":["create","rename","remove","set_gain","toggle_mute"]},"channelId":{"type":"string"},"name":{"type":"string"},"shortCode":{"type":"string"},"colorHex":{"type":"integer"},"gain":{"type":"number","minimum":0.0,"maximum":2.0}}}</code> |
| `tunner_patchbay_connect_plug` | Connects or disconnects a modular plug to/from a patchbay channel bus. | <code>{"type":"object","required":["action","plugId"],"properties":{"action":{"type":"string","enum":["connect","disconnect"]},"plugId":{"type":"string"},"channelId":{"type":"string"},"label":{"type":"string"},"plugType":{"type":"string"},"toolId":{"type":"string"}}}</code> |
| `tunner_patchbay_publish_params` | Publishes full-duplex playback parameters (title, BPM, Camelot key, playing state, positionMs) onto a patchbay channel bus. | <code>{"type":"object","required":["channelId"],"properties":{"channelId":{"type":"string"},"title":{"type":"string"},"bpm":{"type":"number","minimum":20.0,"maximum":300.0},"key":{"type":"string"},"isPlaying":{"type":"boolean"},"positionMs":{"type":"integer","minimum":0}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://audio/matrix` | Audio Device Matrix | `application/json` | Hardware audio matrix configuration, 3-band EQ, master compressor, gains, channel routings, and master capture state. |
| `tunner://audio/clock` | Studio Master Clock | `application/json` | Real-time state of the unified Studio Master Clock and global transport. |
| `tunner://audio/meters` | Master Stereo Meters | `application/json` | Latest stereo RMS, peak dBFS, clipping indicator, and dynamics gain reduction telemetry. |
| `tunner://audio/dsp/status` | DSP Bridge & Effects Status | `application/json` | Native FFI/SIMD DSP bridge availability, latest benchmark telemetry, Schroeder reverb, and 3D binaural panner parameters. |
| `tunner://channels/patchbay` | Modular Channel Patchbay | `application/json` | Complete topology of channel buses, registered modular plugs, active connections, and compiled DSP opcode sequence. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `tunner_mastering_chain_setup` | Guides the agent to inspect audio matrix and stereo meters, diagnose clipping/headroom, and configure 3-band EQ and dynamics compression for a target genre. | <code>[{"name":"targetGenre","description":"Target musical profile (e.g., vocal_academic, club_mix, acoustic_chamber).","required":false}]</code> |
| `tunner_patchbay_routing_wizard` | Guides the agent to inspect tunner://channels/patchbay and construct a loop-free routing topology between Score, DJ, and Modular Rack buses. | <code>[{"name":"goal","description":"Routing objective (e.g., sync_dj_and_score, vocal_monitoring).","required":false}]</code> |
| `tunner_audio_diagnostics_and_latency_audit` | Runs DSP throughput benchmarks and inspects buffer latency and native FFI availability to emit technical audio recommendations. | <code>[]</code> |

## 5.2 Módulo `tuner_acoustic`

Detección de tono, conversión nota/frecuencia, temperamentos y análisis acústico.

**Fuente:** [`lib/mcp/modules/tuner_acoustic_mcp_module.dart`](../../lib/mcp/modules/tuner_acoustic_mcp_module.dart)  
**Primitivas:** 6 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_detect_pitch_wav` | Runs sliding-window McLeod Pitch Method (MPM) contour analysis on a WAV file inside the workspace, computing median/mean pitch, dominant note, and cents deviation against a chosen temperament. | <code>{"type":"object","required":["wavFilePath"],"properties":{"wavFilePath":{"type":"string"},"windowSize":{"type":"integer","minimum":256,"maximum":16384},"hopSize":{"type":"integer","minimum":64,"maximum":8192},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"temperamentId":{"type":"string"},"rootKey":{"type":"integer","minimum":0,"maximum":11},"anchorA4":{"type":"boolean"},"minClarity":{"type":"number","minimum":0.05,"maximum":0.99},"silenceThreshold":{"type":"number","minimum":0.0001,"maximum":0.5},"rigorPreset":{"type":"string","enum":["beginner","balancedRehearsal","studioRecording","noisyStage","conservatoryMastery","custom"]},"applyDcBlocker":{"type":"boolean"},"maxFrames":{"type":"integer","minimum":1,"maximum":5000}}}</code> |
| `tunner_frequency_to_note` | Maps a frequency in Hz (or noteName) to solfege/English note names, MIDI number, target frequency, and cents deviation under a selected historical temperament. | <code>{"type":"object","properties":{"frequencyHz":{"type":"number","minimum":27.5,"maximum":4186.01},"noteName":{"type":"string"},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"temperamentId":{"type":"string"},"rootKey":{"type":"integer","minimum":0,"maximum":11},"anchorA4":{"type":"boolean"}}}</code> |
| `tunner_temperament_table` | Computes the 12-tone chromatic frequency and cents-offset table for a given historical temperament, tonic rootKey, octave, and A4 reference. | <code>{"type":"object","required":["temperamentId"],"properties":{"temperamentId":{"type":"string"},"rootKey":{"type":"integer","minimum":0,"maximum":11},"octave":{"type":"integer","minimum":0,"maximum":8},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"anchorA4":{"type":"boolean"}}}</code> |
| `tunner_analyze_harmonics_wav` | Performs directed Hann-windowed DFT harmonic series analysis on a WAV file, with optional auto-F0 detection, returning partial amplitudes, spectral centroid, THD %, and timbre classification. | <code>{"type":"object","required":["wavFilePath"],"properties":{"wavFilePath":{"type":"string"},"fundamentalHz":{"type":"number","minimum":27.5,"maximum":4186.01},"startTimeMs":{"type":"integer","minimum":0},"windowSize":{"type":"integer","minimum":256,"maximum":16384},"maxHarmonics":{"type":"integer","minimum":1,"maximum":24}}}</code> |
| `tunner_analyze_noise_floor_wav` | Measures ambient RMS, peak RMS, DC-offset, and recommended noise gate threshold on a WAV file using SignalConditioningFilter. | <code>{"type":"object","required":["wavFilePath"],"properties":{"wavFilePath":{"type":"string"},"frameSize":{"type":"integer","minimum":128,"maximum":16384}}}</code> |
| `tunner_simulate_echo_suppression` | Simulates AcousticEchoSuppressor (AES) blanking window behavior on a timeline of metronome click timestamps and detected pitch events. | <code>{"type":"object","required":["clickTimestampsMs","pitchEvents"],"properties":{"clickTimestampsMs":{"type":"array","items":{"type":"integer","minimum":0}},"pitchEvents":{"type":"array","items":{"type":"object","required":["timeMs","pitchHz"],"properties":{"timeMs":{"type":"integer","minimum":0},"pitchHz":{"type":"number","minimum":0.0}}}},"blankingDurationMs":{"type":"integer","minimum":1,"maximum":500}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://tuner/temperaments` | Historical Temperaments Catalog | `application/json` | Complete catalog of the 11 historical and microtonal temperaments in TemperamentEngine. |
| `tunner://tuner/rigor-presets` | Acoustic Rigor Presets | `application/json` | Catalog of the 6 acoustic rigor profiles (AcousticRigorPreset) with DSP sensitivity parameters. |
| `tunner://tuner/note-reference` | Chromatic Note Reference (Octave 4, A4=440 Hz) | `application/json` | Canonical chromatic reference table mapping solfege and English note names to MIDI numbers and 12-EDO frequencies at A4=440 Hz. |
| `tunner://acoustic-lab/harmonic-intervals` | Harmonic Series Partials and THD Thresholds | `application/json` | Canonical table of the first 8 harmonic series partials and Total Harmonic Distortion (THD) timbre classification thresholds. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `audit_recording_intonation_and_timbre` | Guided acoustic audit pipeline combining noise-floor analysis, pitch contour detection under a temperament, and harmonic series timbre analysis. | <code>[{"name":"wavFilePath","description":"Workspace-relative path to the WAV recording.","required":true},{"name":"temperamentId","description":"Target temperament ID (default equal).","required":false},{"name":"a4Ref","description":"Concert pitch A4 in Hz (default 440.0).","required":false}]</code> |
| `compare_historical_temperaments` | Guided comparison of 12-EDO, Just Intonation, Werckmeister III, and Vallotti frequency tables in a target key. | <code>[{"name":"rootKey","description":"Chromatic tonic index 0..11 (default 0 = C/Do).","required":false},{"name":"octave","description":"Target octave 0..8 (default 4).","required":false},{"name":"a4Ref","description":"Concert pitch A4 in Hz (default 440.0).","required":false}]</code> |

## 5.3 Módulo `autotune_metronome`

Procesamiento vocal offline, cuantización de afinación, transcripción, metrónomo y análisis de tap tempo.

**Fuente:** [`lib/mcp/modules/autotune_metronome_mcp_module.dart`](../../lib/mcp/modules/autotune_metronome_mcp_module.dart)  
**Primitivas:** 6 tools, 3 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_vocal_autotune_wav` | Autonomously extracts F0 contour and applies TD-PSOLA pitch correction with optional formant preservation to a WAV file inside the workspace. | <code>{"type":"object","required":["inputWavPath"],"properties":{"inputWavPath":{"type":"string"},"outputWavPath":{"type":"string"},"scaleRoot":{"type":"integer","minimum":0,"maximum":11},"scaleType":{"type":"string","enum":["chromatic","major","naturalMinor","harmonicMinor","majorPentatonic","minorPentatonic","blues"]},"preset":{"type":"string","enum":["naturalStudio","smoothPop","hardTuneUrban","vocalDoubler"]},"retuneSpeedMs":{"type":"number","minimum":0.0,"maximum":500.0},"correctionAmount":{"type":"number","minimum":0.0,"maximum":1.0},"formantPreservation":{"type":"boolean"},"leadVocalMix":{"type":"number","minimum":0.0,"maximum":1.0},"a4Reference":{"type":"number","minimum":220.0,"maximum":880.0},"windowSize":{"type":"integer","minimum":256,"maximum":16384},"hopSize":{"type":"integer","minimum":64,"maximum":8192},"crossfadeMs":{"type":"number","minimum":0.0,"maximum":40.0}}}</code> |
| `tunner_vocal_quantize_pitch` | Quantizes a detected pitch in Hz to the nearest allowed pitch class of a configured musical scale using ScaleQuantizer. | <code>{"type":"object","required":["detectedPitchHz","config"],"properties":{"detectedPitchHz":{"type":"number","minimum":0.0,"maximum":20000.0},"config":{"type":"object"},"deltaSeconds":{"type":"number","minimum":0.001,"maximum":1.0}}}</code> |
| `tunner_vocal_wav_to_score` | Extracts a pitch contour from a vocal WAV file and transcribes it into a quantized HierarchicalScore via VocalScoreConverter. | <code>{"type":"object","required":["inputWavPath","bpm"],"properties":{"inputWavPath":{"type":"string"},"title":{"type":"string"},"bpm":{"type":"integer","minimum":30,"maximum":300},"timeSignatureNumerator":{"type":"integer","minimum":1,"maximum":16},"timeSignatureDenominator":{"type":"integer","minimum":1,"maximum":16},"preferCorrectedPitch":{"type":"boolean"},"setAsActiveScore":{"type":"boolean"},"snapToScale":{"type":"object","required":["rootKey","scaleType"],"properties":{"rootKey":{"type":"integer","minimum":0,"maximum":11},"scaleType":{"type":"string"}}}}}</code> |
| `tunner_vocal_snap_score_to_scale` | Snaps all pitched notes in a SongPackage JSON object to the nearest allowed degree of a target scale (Melodyne-style 1-Tap Snap). | <code>{"type":"object","required":["scorePackageJson","rootKey","scaleType"],"properties":{"scorePackageJson":{"type":"object"},"rootKey":{"type":"integer","minimum":0,"maximum":11},"scaleType":{"type":"string"}}}</code> |
| `tunner_metronome_generate_click_wav` | Generates a deterministic 16-bit mono WAV metronome click-track supporting simple and compound meters (3/4, 4/4, 6/8, etc.), subdivisions, and count-in bars. | <code>{"type":"object","required":["bpm","bars","outputPath"],"properties":{"bpm":{"type":"integer","minimum":20,"maximum":300},"numerator":{"type":"integer","minimum":1,"maximum":32},"denominator":{"type":"integer","minimum":1,"maximum":16},"bars":{"type":"integer","minimum":1,"maximum":256},"countInBars":{"type":"integer","minimum":0,"maximum":16},"subdivision":{"type":"integer","minimum":1,"maximum":4},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"outputPath":{"type":"string"}}}</code> |
| `tunner_metronome_analyze_tap_tempo` | Analyzes a sequence of tap timestamps in milliseconds using TapTempoEngine to compute weighted BPM, jitter statistics, and Italian tempo mark. | <code>{"type":"object","required":["timestampsMs"],"properties":{"timestampsMs":{"type":"array","minItems":1,"items":{"type":"integer","minimum":0}},"minBpm":{"type":"integer","minimum":20,"maximum":250},"maxBpm":{"type":"integer","minimum":40,"maximum":300},"inactivityTimeoutMs":{"type":"integer","minimum":500,"maximum":10000}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://vocal-autotune/scales` | Vocal AutoTune Musical Scales | `application/json` | Catalog of the 7 musical scales supported by VocalScaleType and their semitone intervals. |
| `tunner://vocal-autotune/presets` | Vocal AutoTune Presets | `application/json` | Canonical AutoTuneConfigEntity presets (naturalStudio, smoothPop, hardTuneUrban, vocalDoubler). |
| `tunner://metronome/tempo-marks` | Italian Tempo Marks Catalog | `application/json` | Canonical catalog of the 8 standard Italian tempo markings (Larghissimo to Prestissimo) with BPM ranges. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `vocal_take_postproduction_pipeline` | Guided vocal post-production pipeline: pitch audit, preset selection, autonomous TD-PSOLA autotune rendering, and voice-to-score transcription. | <code>[{"name":"inputWavPath","description":"Workspace-relative path to the raw vocal WAV take.","required":true},{"name":"scaleRoot","description":"Chromatic tonic index 0..11 (default 0 = Do/C).","required":false},{"name":"scaleType","description":"Target VocalScaleType (default major).","required":false},{"name":"bpm","description":"Target transcription tempo in BPM (default 120).","required":false}]</code> |
| `build_rehearsal_click_track` | Guided workflow to calibrate tempo via tap-tempo analysis, inspect Italian tempo markings, and render a rehearsal click-track WAV. | <code>[{"name":"bpm","description":"Target BPM if already known (default 108).","required":false},{"name":"meter","description":"Time signature such as 3/4, 4/4, or 6/8 (default 4/4).","required":false},{"name":"bars","description":"Number of rehearsal bars (default 8).","required":false}]</code> |

## 5.4 Módulo `synth_drone`

Síntesis offline de tonos, scores, SoundFont, voces polifónicas, drones y stems.

**Fuente:** [`lib/mcp/modules/synth_drone_mcp_module.dart`](../../lib/mcp/modules/synth_drone_mcp_module.dart)  
**Primitivas:** 7 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_synth_tone_wav` | Synthesizes a canonical 16-bit mono WAV file for a pure sine tone, harmonic musical note, or atonal metronome woodblock click. | <code>{"type":"object","required":["type"],"properties":{"type":{"type":"string","enum":["sine","musical_note","metronome_click"]},"frequencyHz":{"type":"number","minimum":20.0,"maximum":20000.0},"durationSeconds":{"type":"number","minimum":0.02,"maximum":30.0},"isDownbeat":{"type":"boolean"},"seamlessLoop":{"type":"boolean"},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"outputPath":{"type":"string"}}}</code> |
| `tunner_synth_score_wav` | Renders the active session score, a provided scoreJson, or a list of timed MIDI note events to a canonical 16-bit mono WAV file via OfflineScoreWavRenderer. | <code>{"type":"object","required":["outputPath"],"properties":{"outputPath":{"type":"string"},"scoreJson":{"type":"object"},"fullScoreJson":{"type":"object"},"sampleFormat":{"type":"string","enum":["pcm16","pcm24","ieeeFloat32"]},"enableTpdfDither":{"type":"boolean"},"notes":{"type":"array","items":{"type":"object","required":["startSeconds","durationSeconds","midiPitch"],"properties":{"startSeconds":{"type":"number","minimum":0.0},"durationSeconds":{"type":"number","minimum":0.02},"midiPitch":{"type":"integer","minimum":0,"maximum":127},"velocity":{"type":"integer","minimum":1,"maximum":127},"patch":{"type":"integer","minimum":0,"maximum":127}}}},"bpm":{"type":"integer","minimum":20,"maximum":300},"totalDurationSeconds":{"type":"number","minimum":0.1,"maximum":300.0},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"engine":{"type":"string","enum":["additive","sf2","polyphonic"]},"sf2Patch":{"type":"integer","minimum":0,"maximum":127}}}</code> |
| `tunner_sf2_load_bank` | Loads and inspects an external SoundFont2 (.sf2) bank from the sandboxed workspace, or resets to the built-in Tunner Acoustic Essentials bank. | <code>{"type":"object","properties":{"sf2FilePath":{"type":"string"},"resetToEssentials":{"type":"boolean"}}}</code> |
| `tunner_sf2_render_note` | Renders a single MIDI note using the active SoundFont2 bank and patch to a WAV file inside the workspace. | <code>{"type":"object","required":["midiPitch","outputPath"],"properties":{"midiPitch":{"type":"integer","minimum":0,"maximum":127},"patch":{"type":"integer","minimum":0,"maximum":127},"durationSeconds":{"type":"number","minimum":0.05,"maximum":30.0},"velocity":{"type":"integer","minimum":1,"maximum":127},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"outputPath":{"type":"string"}}}</code> |
| `tunner_polyphonic_render_chord` | Renders a polyphonic chord using PolyphonicVoicePool to a stereo 16-bit WAV file inside the workspace. | <code>{"type":"object","required":["midiNotes","durationSeconds","outputPath"],"properties":{"midiNotes":{"type":"array","minItems":1,"items":{"type":"integer","minimum":0,"maximum":127}},"waveform":{"type":"string","enum":["sine","sawtooth","pulse","triangle"]},"durationSeconds":{"type":"number","minimum":0.05,"maximum":30.0},"velocity":{"type":"number","minimum":0.05,"maximum":1.0},"adsr":{"type":"object","properties":{"attack":{"type":"number","minimum":0.001,"maximum":5.0},"decay":{"type":"number","minimum":0.001,"maximum":5.0},"sustain":{"type":"number","minimum":0.0,"maximum":1.0},"release":{"type":"number","minimum":0.001,"maximum":5.0}}},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"outputPath":{"type":"string"}}}</code> |
| `tunner_export_stems_and_midi` | Synthesizes individual audio stems, stereo master mixdown WAV, and Standard MIDI File (SMF) for a score and persists them inside the workspace. | <code>{"type":"object","required":["bpm","trackTitle"],"properties":{"scoreJson":{"type":"object"},"fullScoreJson":{"type":"object"},"bpm":{"type":"integer","minimum":20,"maximum":300},"trackTitle":{"type":"string"},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"sampleFormat":{"type":"string","enum":["pcm16","pcm24","ieeeFloat32"]},"enableTpdfDither":{"type":"boolean"},"engine":{"type":"string","enum":["additive","sf2","polyphonic"]},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"includeMasterMixdown":{"type":"boolean"},"includeIndividualStems":{"type":"boolean"},"includeMidiFile":{"type":"boolean"},"includeMelodyTrack":{"type":"boolean"},"includeMetronomeTrack":{"type":"boolean"},"includeAccompanimentTrack":{"type":"boolean"},"outputSubfolder":{"type":"string"}}}</code> |
| `tunner_drone_generate_wav` | Generates a seamless looping harmonic pedal drone WAV file with configurable timbre, fifth/octave harmonics, volume, A4 reference, and historical temperament. | <code>{"type":"object","required":["rootNoteIndex","octave","outputPath"],"properties":{"rootNoteIndex":{"type":"integer","minimum":0,"maximum":11},"octave":{"type":"integer","minimum":0,"maximum":8},"includeFifth":{"type":"boolean"},"includeOctave":{"type":"boolean"},"timbre":{"type":"string","enum":["pureSine","warmFlute","richCello","organ"]},"harmonicBalance":{"type":"number","minimum":0.0,"maximum":1.0},"volume":{"type":"number","minimum":0.0,"maximum":1.0},"a4Ref":{"type":"number","minimum":220.0,"maximum":880.0},"temperamentId":{"type":"string"},"temperamentRootKey":{"type":"integer","minimum":0,"maximum":11},"durationSeconds":{"type":"number","minimum":0.2,"maximum":30.0},"sampleRate":{"type":"integer","minimum":8000,"maximum":96000},"outputPath":{"type":"string"}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://synth/soundfonts/active` | Active SoundFont2 Bank | `application/json` | Metadata of the currently loaded SoundFont2 (.sf2) bank and its available GM presets. |
| `tunner://synth/polyphonic/state` | Polyphonic Voice Pool State | `application/json` | Current configuration and active voice telemetry of the PolyphonicVoicePool engine. |
| `tunner://drone/timbres` | Harmonic Drone Timbres Catalog | `application/json` | Available procedural timbres for harmonic pedal drone synthesis. |
| `tunner://drone/config/default` | Default Harmonic Drone Configuration | `application/json` | Canonical default HarmonicDroneConfig and its calculated frequencies at A4=440 Hz. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `compose_and_render_practice_backing` | Guided workflow to configure a score, synthesize a reference harmonic drone in a target temperament, and export stems + master WAV + MIDI. | <code>[{"name":"key","description":"Target musical key or tonic (e.g., C, D, La).","required":false},{"name":"bpm","description":"Practice tempo in BPM (default 100).","required":false},{"name":"temperamentId","description":"Historical temperament identifier (default equal).","required":false}]</code> |
| `audition_soundfont_instrument_range` | Guided workflow to load an external .sf2 SoundFont bank, inspect presets, and render audition notes across octaves. | <code>[{"name":"sf2FilePath","description":"Workspace-relative path to the .sf2 SoundFont file.","required":true},{"name":"patch","description":"Optional GM patch number (0..127) to audition.","required":false}]</code> |

## 5.5 Módulo `modular_rack`

Topología de rack modular, energía, conexiones, señales y presets.

**Fuente:** [`lib/mcp/modules/modular_rack_mcp_module.dart`](../../lib/mcp/modules/modular_rack_mcp_module.dart)  
**Primitivas:** 11 tools, 3 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_rack_add_module` | Mounts a new module onto the modular rack and registers its interoperability node and ports in SignalBus. | <code>{"type":"object","properties":{"module_type":{"type":"string","enum":["strobe_tuner","metronome","score_notation","practice_recorder","vocal_autotune","harmonic_drone","spectrogram","chord_analyzer","guided_lessons","ear_trainer","dj_console","stem_mixer"]},"custom_id":{"type":"string"},"title":{"type":"string"},"is_powered_on":{"type":"boolean"}},"required":["module_type"]}</code> |
| `tunner_rack_remove_module` | Removes a mounted module by ID and unregisters its node and associated connections from SignalBus. | <code>{"type":"object","properties":{"module_id":{"type":"string"}},"required":["module_id"]}</code> |
| `tunner_rack_set_module_power` | Turns a mounted rack module on or off. | <code>{"type":"object","properties":{"module_id":{"type":"string"},"is_powered_on":{"type":"boolean"}},"required":["module_id","is_powered_on"]}</code> |
| `tunner_rack_validate_patch` | Validates a proposed point-to-point cable between two ports against PortPermissionBroker and SynergyPolicyEngine without mutating the bus. | <code>{"type":"object","properties":{"source_module_id":{"type":"string"},"source_port_id":{"type":"string"},"dest_module_id":{"type":"string"},"dest_port_id":{"type":"string"}},"required":["source_module_id","source_port_id","dest_module_id","dest_port_id"]}</code> |
| `tunner_rack_patch_ports` | Patches a point-to-point or broadcast cable in SignalBus with strict DAG anti-cycle validation, PortPermissionBroker, and SynergyPolicyEngine enforcement. | <code>{"type":"object","properties":{"source_module_id":{"type":"string"},"source_port_id":{"type":"string"},"dest_module_id":{"type":"string"},"dest_port_id":{"type":"string"},"broadcast":{"type":"boolean"},"gain":{"type":"number","minimum":0.0,"maximum":2.0},"is_muted":{"type":"boolean"}},"required":["source_module_id","source_port_id"]}</code> |
| `tunner_rack_update_connection` | Mutates gain [0.0, 2.0], mute state, or enabled state of an existing SignalBus cable. | <code>{"type":"object","properties":{"connection_id":{"type":"string"},"gain":{"type":"number","minimum":0.0,"maximum":2.0},"is_muted":{"type":"boolean"},"is_enabled":{"type":"boolean"}},"required":["connection_id"]}</code> |
| `tunner_rack_unpatch` | Disconnects and removes a cable from SignalBus by connection_id. | <code>{"type":"object","properties":{"connection_id":{"type":"string"}},"required":["connection_id"]}</code> |
| `tunner_rack_load_preset` | Loads a canonical modular rack preset (default, calentamiento, transcripcion_partitura, produccion_vocal, dj_studio), clearing previous modules and routes. | <code>{"type":"object","properties":{"preset_name":{"type":"string","enum":["default","calentamiento","transcripcion_partitura","produccion_vocal","dj_studio"]}},"required":["preset_name"]}</code> |
| `tunner_rack_inject_signal` | Injects a typed AtomicSignalEvent into SignalBus from a registered output port (or global broadcast) for deterministic headless testing and orchestration. | <code>{"type":"object","properties":{"source_module_id":{"type":"string"},"source_port_id":{"type":"string"},"signal_type":{"type":"string","enum":["temporal_clock","pitch_events","tuning_calibration","transport_control","audio_pcm"]},"payload":{"type":"object"},"broadcast":{"type":"boolean"}},"required":["source_module_id","source_port_id","signal_type","payload"]}</code> |
| `tunner_rack_export_topology` | Exports the complete modular rack topology (modules and SignalBus connections) as JSON, optionally writing it to a sandboxed file path inside the workspace. | <code>{"type":"object","properties":{"output_path":{"type":"string","description":"Optional workspace file path to persist the topology JSON."}}}</code> |
| `tunner_rack_restore_topology` | Restores a complete modular rack topology from a workspace JSON file or an inline topology JSON object. | <code>{"type":"object","properties":{"file_path":{"type":"string","description":"Workspace path to a previously exported topology JSON file."},"topology":{"type":"object","description":"Inline topology JSON object (used when file_path is omitted)."}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://rack/topology` | Modular Rack Topology | `application/json` | Complete topology of mounted rack modules, power states, declared ports, and active SignalBus connections. |
| `tunner://rack/catalog` | Modular Rack Catalog | `application/json` | Canonical catalog of all supported RackModuleType definitions with standard input/output ports and SignalType definitions. |
| `tunner://rack/telemetry` | SignalBus Node Telemetry | `application/json` | Per-node SignalBus execution telemetry including processed event counts, last received signal types, and session state. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `rack_build_hyper_synergy` | Mounts and patches a validated Hyper-Synergy modular rack topology tailored to a musical or pedagogical goal. | <code>[{"name":"pedagogical_goal","description":"Target practice or studio workflow goal.","required":true}]</code> |
| `rack_audit_routing_safety` | Audits the current modular rack topology for acoustic safety, orphan or powered-off modules, and gain staging anomalies. | <code>[{"name":"focus_area","description":"Optional audit focus (e.g., \"gain staging\", \"orphan nodes\").","required":false}]</code> |

## 5.6 Módulo `dj_mixer`

Análisis de pistas, decks, mezcla, loops, sincronización armónica y render de transiciones/stems.

**Fuente:** [`lib/mcp/modules/dj_mixer_mcp_module.dart`](../../lib/mcp/modules/dj_mixer_mcp_module.dart)  
**Primitivas:** 10 tools, 4 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_dj_analyze_track` | Statelessly decodes a local WAV file inside the workspace and estimates BPM, multi-window Camelot key, duration, and RGB spectral waveform summary. | <code>{"type":"object","properties":{"file_path":{"type":"string","description":"Workspace-relative or sandboxed path to a WAV file."},"deck_id":{"type":"string","enum":["A","B"],"description":"Optional deck label for the analysis summary (does not mutate deck state)."},"waveform_buckets":{"type":"integer","minimum":8,"maximum":512,"description":"Number of RGB spectral summary buckets (default 64)."}},"required":["file_path"]}</code> |
| `tunner_dj_check_harmonic_compatibility` | Evaluates Camelot Wheel harmonic compatibility between two keys and computes the optimal semitone shift. | <code>{"type":"object","properties":{"source_key":{"type":"string","description":"Source Camelot key code (1A..12B)."},"target_key":{"type":"string","description":"Target Camelot key code (1A..12B)."}},"required":["source_key","target_key"]}</code> |
| `tunner_dj_load_deck` | Loads a WAV file from the workspace into Deck A or Deck B with optional automatic BPM and Camelot key analysis. | <code>{"type":"object","properties":{"deck_id":{"type":"string","enum":["A","B"]},"file_path":{"type":"string","description":"Workspace-relative or sandboxed path to a WAV file."},"title":{"type":"string"},"artist":{"type":"string"},"auto_analyze":{"type":"boolean","description":"Run BPM and Camelot analysis on load (default true)."}},"required":["deck_id","file_path"]}</code> |
| `tunner_dj_configure_deck_dsp` | Configures volume, trim, 3-band EQ, EQ kills, bipolar filter, beat-synced delay, and 4-stem isolation presets for Deck A or Deck B. | <code>{"type":"object","properties":{"deck_id":{"type":"string","enum":["A","B"]},"volume":{"type":"number","minimum":0.0,"maximum":1.0},"trim":{"type":"number","minimum":0.0,"maximum":2.0},"eq_low":{"type":"number","minimum":0.0,"maximum":1.5},"eq_mid":{"type":"number","minimum":0.0,"maximum":1.5},"eq_high":{"type":"number","minimum":0.0,"maximum":1.5},"toggle_kill_band":{"type":"string","enum":["low","mid","high"]},"filter":{"type":"number","minimum":-1.0,"maximum":1.0},"delay_active":{"type":"boolean"},"delay_division":{"type":"string","enum":["halfBeat","quarterBeat","eighthBeat","sixteenthBeat"]},"delay_feedback":{"type":"number","minimum":0.0,"maximum":0.8},"delay_dry_wet":{"type":"number","minimum":0.0,"maximum":1.0},"stem_preset":{"type":"string","enum":["acapella","instrumental","rhythm","reset"]}},"required":["deck_id"]}</code> |
| `tunner_dj_control_mixer_and_loops` | Controls DJ crossfader position/curve, master volume, quantized auto-loops, beat jumps, slip mode, and hot cues. | <code>{"type":"object","properties":{"crossfader_position":{"type":"number","minimum":-1.0,"maximum":1.0},"crossfader_curve":{"type":"string","enum":["linear","equalPower","constantPower","fastCut","sharpCut"]},"master_volume":{"type":"number","minimum":0.0,"maximum":1.0},"deck_id":{"type":"string","enum":["A","B"]},"loop_action":{"type":"string","enum":["engage","toggle","exit","halve","double"]},"loop_beats":{"type":"number","minimum":0.125,"maximum":32.0},"beat_jump":{"type":"number"},"toggle_slip_mode":{"type":"boolean"},"hot_cue_trigger":{"type":"integer","minimum":1,"maximum":4},"hot_cue_clear":{"type":"integer","minimum":1,"maximum":4}}}</code> |
| `tunner_dj_sync_decks` | Synchronizes target deck BPM and/or Camelot musical key to the opposite deck. | <code>{"type":"object","properties":{"target_deck_id":{"type":"string","enum":["A","B"]},"sync_bpm":{"type":"boolean"},"sync_key":{"type":"boolean"}},"required":["target_deck_id"]}</code> |
| `tunner_dj_render_transition_wav` | Renders an offline Smart Automix transition between Deck A and Deck B (with optional Bass-Swap EQ automation) to a stereo 16-bit PCM WAV file inside the workspace. | <code>{"type":"object","properties":{"deck_a_path":{"type":"string","description":"Optional WAV file path for Deck A; uses currently loaded Deck A buffer if omitted."},"deck_b_path":{"type":"string","description":"Optional WAV file path for Deck B; uses currently loaded Deck B buffer if omitted."},"output_path":{"type":"string","description":"Destination WAV file path inside the workspace."},"direction":{"type":"string","enum":["deckAToDeckB","deckBToDeckA"]},"duration_bars":{"type":"integer","minimum":1,"maximum":64},"enable_bass_swap":{"type":"boolean"},"crossfader_curve":{"type":"string","enum":["linear","equalPower","constantPower","fastCut","sharpCut"]},"reference_bpm":{"type":"number","minimum":40.0,"maximum":240.0},"sample_rate":{"type":"integer","minimum":8000,"maximum":96000}},"required":["output_path"]}</code> |
| `tunner_dj_extract_stem_wav` | Applies 4-stem isolation (acapella, instrumental, rhythm, or custom gains) to an input WAV file and writes the processed WAV inside the workspace. | <code>{"type":"object","properties":{"input_path":{"type":"string"},"output_path":{"type":"string"},"preset":{"type":"string","enum":["acapella","instrumental","rhythm","custom"]},"gains":{"type":"object","properties":{"vocals":{"type":"number","minimum":0.0,"maximum":1.0},"drums":{"type":"number","minimum":0.0,"maximum":1.0},"bass":{"type":"number","minimum":0.0,"maximum":1.0},"melody":{"type":"number","minimum":0.0,"maximum":1.0}}}},"required":["input_path","output_path","preset"]}</code> |
| `tunner_mixer_configure_track` | Configures volume, stereo pan, mute, and solo flags for a track in the multi-track stem mixer. | <code>{"type":"object","properties":{"track_id":{"type":"string"},"title":{"type":"string"},"volume":{"type":"number","minimum":0.0,"maximum":1.0},"pan":{"type":"number","minimum":-1.0,"maximum":1.0},"is_muted":{"type":"boolean"},"is_solo":{"type":"boolean"},"add_if_missing":{"type":"boolean"}},"required":["track_id"]}</code> |
| `tunner_mixer_render_stems_wav` | Renders a stereo 16-bit PCM WAV mixdown from multiple WAV stem files using constant-power panning, mute/solo logic, and soft-knee master limiting. | <code>{"type":"object","properties":{"stems":{"type":"array","items":{"type":"object","properties":{"track_id":{"type":"string"},"file_path":{"type":"string"},"title":{"type":"string"},"volume":{"type":"number","minimum":0.0,"maximum":1.0},"pan":{"type":"number","minimum":-1.0,"maximum":1.0},"is_muted":{"type":"boolean"},"is_solo":{"type":"boolean"}},"required":["track_id","file_path"]}},"output_path":{"type":"string"},"sample_rate":{"type":"integer","minimum":8000,"maximum":96000},"master_gain":{"type":"number","minimum":0.0,"maximum":2.0}},"required":["stems","output_path"]}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://dj/state` | DJ Console Live Headless State | `application/json` | Complete state of Decks A and B, crossfader, EQ, FX, 4-Stems, loops, hot cues, Camelot compatibility, and Smart Automix. |
| `tunner://dj/camelot-wheel` | Camelot Harmonic Wheel Table | `application/json` | Canonical 24-key Camelot Wheel (1A-12B) and harmonic compatibility classifications. |
| `tunner://dj/hardware-skins` | DJ Hardware Controller Skins Catalog | `application/json` | Catalog of built-in and custom vector DJ hardware controller skins. |
| `tunner://mixer/state` | Multi-Track Stem Mixer State | `application/json` | Current state of the multi-track stem mixer including volume, stereo pan, mute, solo, and effective linear gain per track. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `dj_harmonic_setlist_planner` | Analyzes a list of WAV tracks and orders them by optimal Camelot Wheel harmonic progression and smooth BPM transitions. | <code>[{"name":"track_paths","description":"Comma-separated workspace WAV file paths to analyze.","required":true},{"name":"target_bpm","description":"Optional target starting BPM for the setlist.","required":false}]</code> |
| `dj_auto_mashup_builder` | Loads an instrumental on Deck A and a vocal track on Deck B, synchronizes BPM and key, isolates acapella stems, and renders a Bass-Swap mashup WAV. | <code>[{"name":"instrumental_path","description":"Workspace WAV path for the instrumental backing track (Deck A).","required":true},{"name":"vocal_path","description":"Workspace WAV path for the vocal track (Deck B).","required":true},{"name":"output_path","description":"Optional output WAV path inside workspace (default mashup_output.wav).","required":false}]</code> |
| `stem_mixdown_engineer` | Inspects the stem mixer state, configures gain, stereo panning, mute/solo for balanced or Minus-One mixes, and renders the stereo WAV mixdown. | <code>[{"name":"mix_goal","description":"Mixing objective (e.g., \"Minus-One vocal backing track\" or \"wide stereo balance\").","required":true},{"name":"output_path","description":"Optional destination WAV path inside workspace.","required":false}]</code> |

## 5.7 Módulo `notation_editor`

Composición, edición, validación, reproducción y exportación de partituras.

**Fuente:** [`lib/mcp/modules/notation_editor_mcp_module.dart`](../../lib/mcp/modules/notation_editor_mcp_module.dart)  
**Primitivas:** 30 tools, 5 resources, 6 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_project_new` | Creates a new musical composition project in ScoreSession using canonical PPQ=960 resolution, with optional initial parts. | <code>{"type":"object","required":["title"],"properties":{"scoreId":{"type":"string","description":"Optional unique identifier for the new project in ScoreSession."},"title":{"type":"string","description":"Title of the musical composition."},"composer":{"type":"string","description":"Name of the composer or arranger."},"bpm":{"type":"integer","minimum":20,"maximum":300,"description":"Tempo in beats per minute (20 to 300)."},"timeSignature":{"type":"string","description":"Time signature such as \"4/4\", \"3/4\", \"6/8\", or additive \"3+2+2/8\"."},"keySignatureFifths":{"type":"integer","minimum":-7,"maximum":7,"description":"Key signature in circle-of-fifths steps from -7 (Cb) to +7 (C#)."},"measureCount":{"type":"integer","minimum":1,"maximum":512,"description":"Initial number of measures to allocate (1 to 512)."},"staffCount":{"type":"integer","minimum":1,"maximum":16,"description":"Initial number of staves in the score (1 to 16)."},"genre":{"type":"string","enum":["classical","baroque","romantic","traditional","jazz","contemporary"],"description":"Musical genre classification (classical, baroque, romantic, traditional, jazz, contemporary)."},"difficulty":{"type":"string","enum":["beginner","intermediate","advanced","virtuoso"],"description":"Pedagogical difficulty level (beginner, intermediate, advanced, virtuoso)."}}}</code> |
| `tunner_part_add` | Adds an instrumental or vocal part to the active project in ScoreSession and allocates its staff across all measures. | <code>{"type":"object","required":["name"],"properties":{"partId":{"type":"string","description":"Unique identifier for the part (e.g. \"melody\", \"piano_acc\"). Auto-generated if omitted."},"name":{"type":"string","description":"Display name of the instrumental or vocal part."},"instrument":{"type":"string","description":"Instrument identifier or icon name (e.g. \"piano\", \"voice\", \"flute\", \"guitar\")."},"clef":{"type":"string","enum":["treble","bass","alto","tenor","percussion"],"description":"Primary clef for the part (treble, bass, alto, tenor, percussion)."},"volume":{"type":"number","minimum":0.0,"maximum":1.0,"description":"Initial mixer volume for the part (0.0 to 1.0)."}}}</code> |
| `tunner_notes_write` | Writes a sequence of notes, chords, or rests into a measure using musical rhythmic figures (no manual tick math required). | <code>{"type":"object","required":["measureIndex","notes"],"properties":{"measureIndex":{"type":"integer","minimum":0,"description":"Zero-based index of the target measure."},"partId":{"type":"string","description":"Identifier of a part registered via tunner_part_add. Overrides staff when provided."},"staff":{"type":"integer","minimum":1,"maximum":16,"description":"One-based target staff number (used when partId is omitted)."},"voice":{"type":"integer","minimum":1,"maximum":16,"description":"One-based polyphonic voice number within the staff (default 1)."},"fillRests":{"type":"boolean","description":"When true (default), fills any remaining measure duration with a rest."},"notes":{"type":"array","description":"Ordered sequence of notes, chords, or rests to write from the start of the measure.","items":{"type":"object","required":["duration"],"properties":{"pitch":{"type":"string","description":"Single pitch with octave (e.g. \"C4\", \"F#5\", \"Bb3\") or \"rest\"/\"--\" for a rest."},"pitches":{"type":"array","description":"Simultaneous pitches for a chord at this rhythmic position (e.g. [\"C3\", \"G3\", \"E4\"]).","items":{"type":"string","description":"Pitch with octave (e.g. \"C4\")."}},"duration":{"type":"string","enum":["whole","half","quarter","eighth","16th","32nd","64th"],"description":"Rhythmic figure: whole, half, quarter, eighth, 16th, 32nd, or 64th."},"dots":{"type":"integer","minimum":0,"maximum":2,"description":"Number of augmentation dots (0, 1, or 2)."},"tuplet":{"type":"object","description":"Optional irregular tuplet ratio (e.g. 3 notes in the time of 2).","required":["actualNotes","normalNotes"],"properties":{"actualNotes":{"type":"integer","minimum":1,"description":"Number of notes played in the tuplet group."},"normalNotes":{"type":"integer","minimum":1,"description":"Number of normal notes whose time is occupied."}}},"dynamic":{"type":"string","enum":["ppp","pp","p","mp","mf","f","ff","fff","sfz","fp"],"description":"Optional dynamic marking (ppp, pp, p, mp, mf, f, ff, fff, sfz, fp)."},"articulation":{"type":"string","enum":["staccato","tenuto","accent","marcato","staccatissimo","fermata","legato"],"description":"Optional articulation marking (staccato, tenuto, accent, marcato, staccatissimo, fermata, legato)."},"lyric":{"type":"string","description":"Optional lyric syllable or word attached to this note."},"tieStart":{"type":"boolean","description":"True if this note starts a tie to the next note."},"tieStop":{"type":"boolean","description":"True if this note ends a tie from the previous note."}}}}}}</code> |
| `tunner_chords_write` | Writes harmonic chord symbols (e.g. "Cmaj7", "Dm7", "G7/B") onto the active project chord track. | <code>{"type":"object","required":["chords"],"properties":{"chords":{"type":"array","description":"List of measure-indexed chord symbol entries.","items":{"type":"object","required":["measureIndex","symbol"],"properties":{"measureIndex":{"type":"integer","minimum":0,"description":"Zero-based index of the target measure."},"symbol":{"type":"string","description":"Chord symbol string (e.g. \"Cmaj7\", \"Am7\", \"F#m7b5\", \"G7/B\")."}}}}}}</code> |
| `tunner_harmonize` | Harmonizes the active score melody with voice-leading rules (avoiding parallel 5ths/8ves, resolving leading tones, and enforcing vocal/instrumental ranges) in chorale (SATB), block, alberti, waltz, arpeggio, or bass style. | <code>{"type":"object","required":["style"],"properties":{"style":{"type":"string","enum":["chorale","block","alberti","waltz","arpeggio","bass"],"description":"Harmonization style: chorale (SATB), block, alberti, waltz, arpeggio, or bass."},"chords":{"type":"array","description":"Optional explicit chord symbols per measure (e.g. [\"C\", \"F\", \"G7\", \"C\"]).","items":{"type":"string","description":"Chord symbol string for a measure."}},"sourceStaff":{"type":"integer","minimum":1,"maximum":16,"description":"One-based source melody staff index (default: 1)."},"isMinorMode":{"type":"boolean","description":"True when harmonizing in minor mode; defaults to false (major)."}},"additionalProperties":false}</code> |
| `tunner_groove_generate` | Generates an idiomatic bass line and General MIDI drum track (MIDI Channel 10) in root_fifth, walking, rock_8, bossa, or waltz style and adds them as real parts in ScoreSession. | <code>{"type":"object","required":["style"],"properties":{"style":{"type":"string","enum":["root_fifth","walking","rock_8","bossa","waltz"],"description":"Groove style: root_fifth, walking, rock_8, bossa, or waltz."},"chords":{"type":"array","description":"Optional chord symbols per measure (e.g. [\"C\", \"G7\"]).","items":{"type":"string","description":"Chord symbol string for a measure."}},"includeBass":{"type":"boolean","description":"Whether to include the bass track (default: true)."},"includeDrums":{"type":"boolean","description":"Whether to include the GM percussion drum track on MIDI Channel 10 (default: true)."}},"additionalProperties":false}</code> |
| `tunner_score_create` | Creates a new polyphonic HierarchicalScore in the active MCP session with optional Grand Staff support. | <code>{"type":"object","required":["title"],"properties":{"scoreId":{"type":"string"},"title":{"type":"string"},"composer":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"keySignatureFifths":{"type":"integer","minimum":-7,"maximum":7},"measureCount":{"type":"integer","minimum":1,"maximum":512},"staffCount":{"type":"integer","minimum":1,"maximum":4}}}</code> |
| `tunner_score_get_measure` | Returns a focused view of a single measure in the active score with metric validation details. | <code>{"type":"object","required":["measureIndex"],"properties":{"measureIndex":{"type":"integer","minimum":0}}}</code> |
| `tunner_score_insert_note` | Inserts or updates a single note or rest ("--") in a measure, preserving independent (staff, voice) polyphony. | <code>{"type":"object","required":["measureIndex","startTick","durationTicks","noteName"],"properties":{"measureIndex":{"type":"integer","minimum":0},"startTick":{"type":"integer","minimum":0},"durationTicks":{"type":"integer","minimum":1},"noteName":{"type":"string"},"voice":{"type":"integer","minimum":1},"staff":{"type":"integer","minimum":1},"isTied":{"type":"boolean"}}}</code> |
| `tunner_score_insert_chord` | Inserts simultaneous chord notes at a given measure and tick within a specific (staff, voice) stream. | <code>{"type":"object","required":["measureIndex","startTick","durationTicks","noteNames"],"properties":{"measureIndex":{"type":"integer","minimum":0},"startTick":{"type":"integer","minimum":0},"durationTicks":{"type":"integer","minimum":1},"noteNames":{"type":"array","items":{"type":"string"}},"voice":{"type":"integer","minimum":1},"staff":{"type":"integer","minimum":1},"isTied":{"type":"boolean"}}}</code> |
| `tunner_score_compose_measures` | Atomically composes or replaces one or more polyphonic measures (supporting staff, voice, chords, rests, and ties) in a single call. | <code>{"type":"object","required":["measures"],"properties":{"measures":{"type":"array","items":{"type":"object","properties":{"index":{"type":"integer","minimum":0},"timeSignature":{"type":"string"},"keySignatureFifths":{"type":"integer","minimum":-7,"maximum":7},"events":{"type":"array","items":{"type":"object","required":["startTick","durationTicks"],"properties":{"startTick":{"type":"integer","minimum":0},"durationTicks":{"type":"integer","minimum":1},"notes":{"type":"array","items":{"type":"string"}},"noteName":{"type":"string"},"isRest":{"type":"boolean"},"voice":{"type":"integer","minimum":1},"staff":{"type":"integer","minimum":1},"isTied":{"type":"boolean"}}}}}}}}}</code> |
| `tunner_score_delete_note` | Deletes a note at the given measure and tick (optionally filtered by noteName, voice, or staff) and replaces emptied slots with a rest. | <code>{"type":"object","required":["measureIndex","startTick"],"properties":{"measureIndex":{"type":"integer","minimum":0},"startTick":{"type":"integer","minimum":0},"noteName":{"type":"string"},"voice":{"type":"integer","minimum":1},"staff":{"type":"integer","minimum":1}}}</code> |
| `tunner_score_add_measure` | Appends or inserts an empty rest measure into the active score. | <code>{"type":"object","properties":{"timeSignature":{"type":"string"},"keySignatureFifths":{"type":"integer","minimum":-7,"maximum":7},"insertAtIndex":{"type":"integer","minimum":0}}}</code> |
| `tunner_score_remove_measure` | Removes the measure at measureIndex (preserving at least 1 measure) and re-indexes remaining measures. | <code>{"type":"object","required":["measureIndex"],"properties":{"measureIndex":{"type":"integer","minimum":0}}}</code> |
| `tunner_score_set_metadata` | Updates score metadata (title, composer, bpm, staffCount) and/or measure timeSignature and keySignatureFifths. | <code>{"type":"object","properties":{"title":{"type":"string"},"composer":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"staffCount":{"type":"integer","minimum":1,"maximum":4},"keySignatureFifths":{"type":"integer","minimum":-7,"maximum":7},"measureIndex":{"type":"integer","minimum":0},"timeSignature":{"type":"string"}}}</code> |
| `tunner_score_quantize` | Quantizes note and rest durations in the active score (or a specific measure) to canonical rhythmic values. | <code>{"type":"object","properties":{"measureIndex":{"type":"integer","minimum":0}}}</code> |
| `tunner_score_transpose` | Transposes all pitched notes in the active score by semitones (-24..24) using canonical MIDI/enharmonic arithmetic. | <code>{"type":"object","required":["semitones"],"properties":{"semitones":{"type":"integer","minimum":-24,"maximum":24},"preferFlats":{"type":"boolean"}}}</code> |
| `tunner_score_validate` | Validates the active score against meter, tessitura ranges, voice leading (parallel fifths/octaves), and tonal spelling. | <code>{"type":"object","properties":{"measureIndex":{"type":"integer","minimum":0,"description":"Optional specific measure index to validate. If omitted, validates all measures."},"checkMeter":{"type":"boolean","description":"Validate sum of note durations against time signature meter."},"checkRanges":{"type":"boolean","description":"Validate note tessitura within standard orchestral A0-C8 range."},"checkVoiceLeading":{"type":"boolean","description":"Check for parallel fifths and octaves between voices."},"checkSpelling":{"type":"boolean","description":"Validate tonal note spelling against key signature fifths."}}}</code> |
| `tunner_score_query` | Queries the active polyphonic score with pagination (startMeasure/measureCount or offset/limit) and format selection (json_compact, abc, roman_analysis). | <code>{"type":"object","properties":{"format":{"type":"string","enum":["json_compact","abc","roman_analysis"],"description":"Output notation representation format."},"startMeasure":{"type":"integer","minimum":0,"description":"Starting measure index (0-based) for pagination."},"measureCount":{"type":"integer","minimum":1,"description":"Number of measures to include in the query."},"offset":{"type":"integer","minimum":0,"description":"Pagination offset in measures (alternative to startMeasure)."},"limit":{"type":"integer","minimum":1,"description":"Pagination limit in measures (alternative to measureCount)."}}}</code> |
| `tunner_render` | Asynchronously renders the active score to requested targets (wav, stems, midi, pdf, musicxml, abc) with GM instrument selection per part, progress reporting, and resource links. | <code>{"type":"object","properties":{"targets":{"type":"array","items":{"type":"string","enum":["wav","stems","midi","pdf","musicxml","abc"]},"description":"Export and render target formats."},"instrumentMap":{"type":"object","description":"General MIDI instrument assignment mapping per part index/ID."},"outputPath":{"type":"string","description":"Optional workspace output filename prefix."}}}</code> |
| `tunner_score_undo` | Reverts the most recent edit on the active score. | <code>{"type":"object","properties":{}}</code> |
| `tunner_score_redo` | Re-applies the most recently undone edit on the active score. | <code>{"type":"object","properties":{}}</code> |
| `tunner_score_preview_note` | Auditions a single note via the headless ScorePlaybackCoordinator and returns its MIDI number and frequency. | <code>{"type":"object","required":["noteName"],"properties":{"noteName":{"type":"string"},"durationSeconds":{"type":"number","minimum":0.05,"maximum":5.0},"velocity":{"type":"number","minimum":0.05,"maximum":1.0}}}</code> |
| `tunner_play` | Starts real score playback on ScorePlaybackCoordinator (and notifies the live GUI via authenticated IPC if connected). | <code>{"type":"object","properties":{"scoreId":{"type":"string"},"startMeasure":{"type":"integer","minimum":0},"startSubTick":{"type":"integer","minimum":0},"bpm":{"type":"number","minimum":20.0,"maximum":300.0}},"additionalProperties":false}</code> |
| `tunner_stop` | Stops (or pauses when pause=true) real score playback on ScorePlaybackCoordinator and notifies the live GUI via IPC. | <code>{"type":"object","properties":{"pause":{"type":"boolean"}},"additionalProperties":false}</code> |
| `tunner_playback_status` | Returns the real-time playback transport state of ScorePlaybackCoordinator. | <code>{"type":"object","properties":{},"additionalProperties":false}</code> |
| `tunner_export_musicxml` | Exports the active score to canonical W3C MusicXML 3.1 (preserving Grand Staff, voices, key signatures, and ties) and optionally writes to workspace. | <code>{"type":"object","properties":{"outputPath":{"type":"string"},"title":{"type":"string"},"composer":{"type":"string"}}}</code> |
| `tunner_export_midi` | Exports the active score to a Standard MIDI File (auto SMF Format 1 for multi-staff/polyphonic scores, or Format 0) and optionally writes to workspace. | <code>{"type":"object","properties":{"outputPath":{"type":"string"},"programNumber":{"type":"integer","minimum":0,"maximum":127},"bpm":{"type":"integer","minimum":20,"maximum":300},"format":{"type":"integer","enum":[0,1]},"staffProgramNumbers":{"type":"object"}}}</code> |
| `tunner_export_abc` | Exports the active score to canonical ABC Notation (preserving key signatures, ties, and multi-voice directives) and optionally writes to workspace. | <code>{"type":"object","properties":{"outputPath":{"type":"string"},"title":{"type":"string"},"composer":{"type":"string"}}}</code> |
| `tunner_export_pdf` | Exports the active score to a printable vector SMuFL PDF (ISO 32000-1) in Pure Dart and optionally writes to workspace. | <code>{"type":"object","properties":{"outputPath":{"type":"string"},"title":{"type":"string"},"composer":{"type":"string"}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://score/active` | Active Score | `application/json` | Paginated hierarchical state of the active polyphonic score in the MCP session (?offset=0&limit=64). |
| `tunner://score/history/status` | Score Undo/Redo History Status | `application/json` | Current state of the central multi-score ScoreSession Undo/Redo stacks. |
| `tunner://score/time-signatures` | Standard Time Signatures | `application/json` | Supported standard time signatures and their sub-tick resolution (16th-note base). |
| `tunner://playback/status` | Score Playback Transport Status | `application/json` | Real-time transport state (isPlaying, bpm, measureIndex, subTick, activeScoreId) of ScorePlaybackCoordinator. |
| `tunner://score/studies/canonical` | Canonical Pedagogical Studies | `application/json` | Catalog of built-in pedagogical scores from HierarchicalScore.getCanonicalStudies(). |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `fix_metric_errors` | Audits metric coverage across all measures in the active score and repairs incomplete or overflowing bars. | <code>[{"name":"targetTimeSignature","description":"Optional expected time signature (e.g. \"4/4\", \"3/4\").","required":false}]</code> |
| `compose_piano_waltz_3_4` | Guides an AI agent to compose a two-hand Grand Staff piano waltz in 3/4, validate metric coverage, and export to MusicXML, MIDI Format 1, and PDF. | <code>[{"name":"title","description":"Title of the piano waltz composition.","required":false},{"name":"key","description":"Target key signature (e.g. \"C Major\", \"A Minor\", \"G Major\").","required":false},{"name":"measures","description":"Number of measures to compose (default: 8).","required":false},{"name":"bpm","description":"Tempo in BPM (default: 108).","required":false}]</code> |
| `harmonize_and_transpose_study` | Reads the active score, adds harmonic chord voicings, and transposes the study to a target instrument tessitura. | <code>[{"name":"targetInstrument","description":"Target instrument name or ID (e.g. \"bb_clarinet\", \"violin\").","required":false},{"name":"semitones","description":"Transposition offset in semitones (-24..24).","required":false}]</code> |
| `tunner_compose_song` | Componer canción: Guía un flujo compositivo completo (forma -> progresión -> melodía -> arreglo -> render) usando el toolset de composición. | <code>[{"name":"title","description":"Título de la canción.","required":false},{"name":"key","description":"Tonalidad (ej. \"C Major\", \"A Minor\").","required":false},{"name":"style","description":"Estilo compositivo o groove.","required":false},{"name":"measures","description":"Número de compases.","required":false},{"name":"bpm","description":"Tempo en BPM.","required":false}]</code> |
| `tunner_harmonize_melody` | Armonizar mi melodía: Lee y valida la partitura activa, aplica armonización inteligente, valida y renderiza. | <code>[{"name":"harmonyStyle","description":"Estilo de armonización (ej. \"triads\", \"bass\", \"chords\").","required":false},{"name":"targetInstrument","description":"Instrumento de destino.","required":false}]</code> |
| `tunner_hum_to_arrangement` | De tarareo a arreglo: Transcribe una melodía tarareada, escribe acordes y notas, armoniza y genera groove rítmico. | <code>[{"name":"grooveStyle","description":"Estilo de groove (ej. \"waltz\", \"bossa\", \"rock_8\").","required":false},{"name":"includeBass","description":"Incluir pista de bajo.","required":false},{"name":"includeDrums","description":"Incluir pista de batería.","required":false}]</code> |

## 5.8 Módulo `importers_omr`

Importación de partituras/audio, OMR para PDF y transcripción de señal.

**Fuente:** [`lib/mcp/modules/importers_omr_mcp_module.dart`](../../lib/mcp/modules/importers_omr_mcp_module.dart)  
**Primitivas:** 7 tools, 2 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_import_score` | Universally imports a score from MusicXML (.musicxml/.xml/.mxl), MIDI (.mid/.midi), ABC (.abc), vector PDF (.pdf), or WAV (.wav) via filePath, contentBase64, or textContent. | <code>{"type":"object","required":["fileName"],"properties":{"filePath":{"type":"string"},"contentBase64":{"type":"string"},"textContent":{"type":"string"},"fileName":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"loadAsActive":{"type":"boolean"}}}</code> |
| `tunner_import_pdf_omr` | Runs headless Vector OMR on a vector PDF score (from workspace filePath or contentBase64) and reconstructs a HierarchicalScore. | <code>{"type":"object","properties":{"filePath":{"type":"string"},"contentBase64":{"type":"string"},"fileName":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"loadAsActive":{"type":"boolean"}}}</code> |
| `tunner_omr_process_geometry` | Invokes VectorOmrEngine directly on raw vector lines and rectangles to reconstruct a HierarchicalScore headless. | <code>{"type":"object","required":["lines"],"properties":{"title":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"loadAsActive":{"type":"boolean"},"lines":{"type":"array","items":{"type":"object","required":["x1","y1","x2","y2"],"properties":{"x1":{"type":"number"},"y1":{"type":"number"},"x2":{"type":"number"},"y2":{"type":"number"}}}},"rects":{"type":"array","items":{"type":"object","required":["x","y","width","height"],"properties":{"x":{"type":"number"},"y":{"type":"number"},"width":{"type":"number"},"height":{"type":"number"},"isFilled":{"type":"boolean"}}}}}}</code> |
| `tunner_transcribe_wav` | Transcribes a WAV audio buffer or workspace file into a rhythmically quantized HierarchicalScore using MPM, with optional OfflinePitchContourAnalyzer diagnostics. | <code>{"type":"object","properties":{"filePath":{"type":"string"},"audioBase64":{"type":"string"},"title":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"minClarity":{"type":"number","minimum":0.1,"maximum":1.0},"silenceRms":{"type":"number","minimum":0.0,"maximum":0.5},"includePitchContour":{"type":"boolean"},"loadAsActive":{"type":"boolean"}}}</code> |
| `tunner_transcribe_audio` | Transcribes monophonic WAV audio (voice, hum, whistle, or instrument) into a quantized HierarchicalScore (PPQ=960) with automatic tempo (IOI) and key (Krumhansl-Schmuckler) estimation, per-note confidence, and uncertainSpans. | <code>{"type":"object","properties":{"wavPath":{"type":"string","description":"Workspace-relative or absolute path to the WAV audio file."},"wavBase64":{"type":"string","description":"Base64-encoded WAV audio bytes (alternative to wavPath)."},"mode":{"type":"string","enum":["voice","hum","whistle","instrument"],"description":"Acoustic source profile: voice, hum, whistle, or instrument (default instrument)."},"bpm":{"type":"integer","minimum":20,"maximum":320,"description":"Optional manual tempo in BPM. Omit to auto-estimate tempo from inter-onset intervals."},"a4ReferenceHz":{"type":"number","minimum":350.0,"maximum":500.0,"description":"Optional A4 tuning reference in Hz (default 440.0)."},"timeSignature":{"type":"string","description":"Optional time signature such as 4/4, 3/4, or 6/8 (default 4/4)."},"title":{"type":"string","description":"Optional title for the transcribed score."},"allowTriplets":{"type":"boolean","description":"Whether to enable triplet subdivisions on the PPQ=960 grid."},"confidenceThreshold":{"type":"number","minimum":0.0,"maximum":1.0,"description":"Optional confidence threshold below which notes are listed in uncertainSpans."},"loadAsActive":{"type":"boolean","description":"Whether to load the resulting HierarchicalScore into ScoreSession (default true)."}}}</code> |
| `tunner_transcribe_frames` | Transcribes a sequence of monophonic or polyphonic pitch frames into a quantized HierarchicalScore using LiveTranscriptionEngine or PolyphonicTranscriptionEngine. | <code>{"type":"object","required":["mode","bpm","frames"],"properties":{"mode":{"type":"string","enum":["monophonic","polyphonic"]},"title":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"loadAsActive":{"type":"boolean"},"frames":{"type":"array","items":{"type":"object","required":["frameDurationMs"],"properties":{"noteName":{"type":"string"},"noteNames":{"type":"array","items":{"type":"string"}},"frequencyHz":{"type":"number"},"clarity":{"type":"number"},"energyRms":{"type":"number"},"frameDurationMs":{"type":"number","minimum":1.0}}}}}}</code> |
| `tunner_pitch_convert` | Converts between Latin/English note names, MIDI numbers (0..127), and frequencies in Hz using CanonicalPitchNotationCodec. | <code>{"type":"object","properties":{"noteName":{"type":"string"},"midiNumber":{"type":"integer","minimum":0,"maximum":127},"frequencyHz":{"type":"number","minimum":15.0,"maximum":20000.0},"a4Ref":{"type":"number","minimum":350.0,"maximum":500.0},"preferFlats":{"type":"boolean"}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://importer/formats` | Supported Import and Export Formats | `application/json` | Lists all score, OMR, and audio formats supported by Tunner in headless Pure Dart mode. |
| `tunner://importer/last-result` | Last Import or Transcription Result | `application/json` | Metadata, counts, and warnings from the most recent import, OMR, or transcription operation in this session. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `convert_score_pipeline` | Guides an AI agent through importing a score from any supported format, validating metric integrity, and exporting to target formats. | <code>[{"name":"sourcePath","description":"Workspace-relative path to the source score file.","required":true},{"name":"targetFormats","description":"Comma-separated export targets (e.g. \"musicxml,midi,pdf\").","required":false}]</code> |
| `transcribe_recording_and_publish` | Transcribes a WAV recording into a clean score, optionally transposes it, and publishes printable PDF and MIDI files. | <code>[{"name":"wavPath","description":"Workspace-relative path to the WAV recording.","required":true},{"name":"bpm","description":"Estimated tempo in BPM (default: 120).","required":false},{"name":"targetKey","description":"Optional target key or transposition description.","required":false}]</code> |

## 5.9 Módulo `harmony_chords`

Análisis armónico, acordes, afinación justa, conducción de voces y tutor armónico.

**Fuente:** [`lib/mcp/modules/harmony_chords_mcp_module.dart`](../../lib/mcp/modules/harmony_chords_mcp_module.dart)  
**Primitivas:** 7 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_analyze_chord_from_pcm` | Identifies a polyphonic chord from raw PCM samples or a workspace WAV file using ChromaVectorCalculator and PolyphonicChordRecognizer (defaults to stateless mode). | <code>{"type":"object","properties":{"samples":{"type":"array","items":{"type":"number"},"description":"Normalized mono PCM samples in [-1.0, 1.0]. Provide either samples or wavPath."},"wavPath":{"type":"string","description":"Workspace-relative or workspace-contained path to a RIFF/WAVE file."},"sampleRate":{"type":"number","default":44100.0,"description":"Sample rate in Hz (overridden by WAV header when wavPath is used)."},"a4Ref":{"type":"number","default":440.0,"description":"Concert pitch reference for A4 in Hz."},"noiseGateRms":{"type":"number","default":0.008,"description":"Minimum RMS energy threshold to reject silence."},"minMidi":{"type":"integer","default":21,"description":"Lowest MIDI note analyzed (21 = A0)."},"maxMidi":{"type":"integer","default":108,"description":"Highest MIDI note analyzed (108 = C8)."},"stateless":{"type":"boolean","default":true,"description":"When true, bypasses temporal hysteresis for atomic one-shot MCP calls."}}}</code> |
| `tunner_analyze_chord_from_frequencies` | Identifies a chord from a discrete map of frequency (Hz) to amplitude pairs. | <code>{"type":"object","required":["frequencyAmplitudes"],"properties":{"frequencyAmplitudes":{"type":"object","additionalProperties":{"type":"number"},"description":"Map of frequency in Hz (as string keys) to linear amplitude values."},"a4Ref":{"type":"number","default":440.0,"description":"Concert pitch reference for A4 in Hz."},"stateless":{"type":"boolean","default":true,"description":"When true, bypasses temporal hysteresis for atomic one-shot MCP calls."}}}</code> |
| `tunner_detect_polyphonic_voicing` | Decomposes simultaneous polyphonic voices (piano/guitar/ensemble) from PCM samples or a workspace WAV file, reporting individual voice cents, salience, harmonic roles, and bass inversion. | <code>{"type":"object","properties":{"samples":{"type":"array","items":{"type":"number"},"description":"Normalized mono PCM samples in [-1.0, 1.0]. Provide either samples or wavPath."},"wavPath":{"type":"string","description":"Workspace-relative or workspace-contained path to a RIFF/WAVE file."},"sampleRate":{"type":"number","default":44100.0},"a4Ref":{"type":"number","default":440.0},"maxVoices":{"type":"integer","default":6},"minMidi":{"type":"integer","default":21},"maxMidi":{"type":"integer","default":108},"noiseGateRms":{"type":"number","default":0.008},"stateless":{"type":"boolean","default":true}}}</code> |
| `tunner_analyze_just_intonation` | Computes Just Intonation target frequency, cents offset vs JI and 12-TET, acoustic beat frequency in Hz, lock status, and tuning advice for a performed frequency against a root. | <code>{"type":"object","required":["userFrequencyHz","rootFrequencyHz"],"properties":{"userFrequencyHz":{"type":"number","description":"Detected user pitch frequency in Hz."},"rootFrequencyHz":{"type":"number","description":"Harmonic root frequency in Hz."},"forcedRole":{"type":"string","description":"Optional HarmonicRole enum name (e.g., majorThird, perfectFifth, harmonicSeventh)."},"rootNoteName":{"type":"string","description":"Optional root note label to record in the active session."},"chordType":{"type":"string","description":"Optional HarmonicChordType enum name for session state."},"updateSession":{"type":"boolean","default":true,"description":"When true, updates tunner://harmony/tutor/session/current."}}}</code> |
| `tunner_calculate_ji_target_frequency` | Calculates the exact Just Intonation target frequency in Hz for a root frequency, HarmonicRole, and optional octave offset. | <code>{"type":"object","required":["rootFrequencyHz","role"],"properties":{"rootFrequencyHz":{"type":"number","description":"Harmonic root frequency in Hz."},"role":{"type":"string","description":"HarmonicRole enum name (e.g., majorThird, perfectFifth)."},"octaveOffset":{"type":"integer","default":0,"description":"Octave transposition offset (e.g., -1, 0, +1)."}}}</code> |
| `tunner_synthesize_ji_reference_chord` | Synthesizes a pure Just Intonation reference chord/drone using HarmonicReferenceSynth and optionally writes a 16-bit mono WAV file inside the workspace. | <code>{"type":"object","required":["rootFrequencyHz"],"properties":{"rootFrequencyHz":{"type":"number","description":"Harmonic root frequency in Hz."},"chordType":{"type":"string","description":"HarmonicChordType enum name (defaults to majorTriad when roles is omitted)."},"roles":{"type":"array","items":{"type":"string"},"description":"Explicit list of HarmonicRole names overriding chordType."},"durationMs":{"type":"integer","default":2000,"description":"Duration in milliseconds (50 to 30000)."},"volume":{"type":"number","default":0.4,"description":"Normalized volume in [0.0, 1.0]."},"sampleRate":{"type":"integer","default":44100,"description":"Sample rate in Hz."},"outputPath":{"type":"string","description":"Optional workspace-contained output path for exporting a 16-bit PCM WAV file."}}}</code> |
| `tunner_harmonic_tutor_configure_session` | Configures the active Harmonic Tutor session state (root note, root frequency, chord type, forced role, drone/listening flags). | <code>{"type":"object","properties":{"rootNoteName":{"type":"string"},"rootFrequencyHz":{"type":"number"},"chordType":{"type":"string"},"forcedRole":{"type":"string"},"clearForcedRole":{"type":"boolean","default":false},"isDroneActive":{"type":"boolean"},"isListening":{"type":"boolean"}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://harmony/chord-qualities` | Supported Chord Qualities Catalog | `application/json` | Canonical catalog of supported harmonic chord qualities, interval formulas, and semitone offsets. |
| `tunner://harmony/just-intonation/roles` | Just Intonation Harmonic Roles Reference | `application/json` | Reference table of all 12 HarmonicRole entries with pure rational p/q ratios, JI cents, and 12-TET offsets. |
| `tunner://harmony/just-intonation/chord-types` | Harmonic Tutor Chord Types Catalog | `application/json` | Catalog of Just Intonation chord types supported by the Harmonic Tutor. |
| `tunner://harmony/tutor/session/current` | Active Harmonic Tutor Session State | `application/json` | Live state of the active Just Intonation Harmonic Tutor session, including root, chord type, drone state, and last analysis. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `conservatory_just_intonation_drill` | Guides a musician or singer to eliminate acoustic beating on a triad or dominant seventh chord in Just Intonation. | <code>[{"name":"rootNote","description":"Target root note and frequency (e.g., C4 = 261.63 Hz).","required":false},{"name":"chordType","description":"HarmonicChordType name (e.g., majorTriad, dominantSeventh).","required":false},{"name":"targetRole","description":"HarmonicRole to practice (e.g., majorThird, harmonicSeventh).","required":false}]</code> |
| `polyphonic_voicing_audit` | Audits a polyphonic chord recording to diagnose per-voice intonation, salience balance, and bass inversion. | <code>[{"name":"wavPath","description":"Workspace path to the polyphonic WAV recording.","required":false},{"name":"instrument","description":"Instrument context (e.g., piano, guitar, string quartet).","required":false}]</code> |

## 5.10 Módulo `instruments`

Catálogo universal, taxonomía instrumental y consulta de rangos/propiedades.

**Fuente:** [`lib/mcp/modules/instruments_mcp_module.dart`](../../lib/mcp/modules/instruments_mcp_module.dart)  
**Primitivas:** 9 tools, 4 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_search_instruments` | Searches and filters the universal instrument catalog by free-text query, Hornbostel-Sachs category, subfamily, MIDI note coverage, or transposing status. | <code>{"type":"object","properties":{"query":{"type":"string","description":"Optional free-text keyword search query."},"category":{"type":"string","description":"Optional Hornbostel-Sachs category name or code (e.g. chordophone, aerophone, vocal)."},"subfamily":{"type":"string","description":"Optional subfamily name or code (e.g. woodwind, brass, plucked_strings)."},"minMidiNote":{"type":"integer","minimum":0,"maximum":127,"description":"Optional MIDI note that the instrument must be able to reach."},"maxMidiNote":{"type":"integer","minimum":0,"maximum":127,"description":"Optional upper MIDI note that the instrument must be able to reach."},"onlyTransposing":{"type":"boolean","description":"When true, returns only transposing instruments (transpositionSemitones != 0)."}}}</code> |
| `tunner_get_instrument_detail` | Retrieves full acoustic, timbral, visual, and scaled tuning specifications for a single instrument by universalId or legacyProfileId. | <code>{"type":"object","required":["instrumentId"],"properties":{"instrumentId":{"type":"string","description":"Universal ID (e.g. aerophone.woodwind.clarinet_bb) or legacy profile ID (e.g. bb_clarinet)."},"referencePitchA4":{"type":"number","minimum":415.0,"maximum":466.0,"default":440.0}}}</code> |
| `tunner_validate_instrument_range` | Validates whether lists of MIDI notes and/or frequencies in Hz fall within the playable acoustic range (tessitura) of an instrument. | <code>{"type":"object","required":["instrumentId"],"properties":{"instrumentId":{"type":"string","description":"Universal ID or legacy profile ID."},"midiNotes":{"type":"array","items":{"type":"integer","minimum":0,"maximum":127},"description":"Optional list of MIDI note numbers to validate."},"frequenciesHz":{"type":"array","items":{"type":"number","exclusiveMinimum":0},"description":"Optional list of frequencies in Hz to validate."}}}</code> |
| `tunner_transpose_note` | Transposes a note between written notation and concert sounding pitch for any instrument, supporting solfege, scientific notation, and enharmonic boundaries (Cb4, E#4, B#3, Fb4). | <code>{"type":"object","required":["note","instrumentId"],"properties":{"note":{"type":"string","description":"Input note in scientific or solfege notation (e.g. C4, Cb4, B#3, E#4, Sib3)."},"instrumentId":{"type":"string","description":"Universal ID or legacy profile ID."},"direction":{"type":"string","enum":["written_to_sounding","sounding_to_written"],"default":"written_to_sounding"},"a4RefHz":{"type":"number","minimum":415.0,"maximum":466.0,"default":440.0},"outputFormat":{"type":"string","enum":["scientific","solfege"],"default":"scientific"}}}</code> |
| `tunner_calculate_microtonal_frequency` | Computes the exact physical frequency in Hz for a MIDI note on an instrument applying concert pitch A4, transposition, historical temperament, and per-note/per-string microtonal detuning. | <code>{"type":"object","required":["instrumentId","midiNote"],"properties":{"instrumentId":{"type":"string"},"midiNote":{"type":"integer","minimum":0,"maximum":127},"stringIndex":{"type":"integer","minimum":0},"referencePitchA4":{"type":"number","minimum":415.0,"maximum":466.0,"default":440.0},"temperamentId":{"type":"string"},"detuningPresetId":{"type":"string"},"customNoteCents":{"type":"object","description":"Map of MIDI note (string key) to cents offset."},"customStringCents":{"type":"object","description":"Map of string index (string key) to cents offset."}}}</code> |
| `tunner_get_standard_tuning` | Derives pure scaled open-string or standard tuning frequencies for an instrument at any concert pitch A4 (e.g. 440 Hz, 442 Hz, 415 Hz). | <code>{"type":"object","required":["instrumentId"],"properties":{"instrumentId":{"type":"string"},"referencePitchA4":{"type":"number","minimum":415.0,"maximum":466.0,"default":440.0}}}</code> |
| `tunner_synthesize_instrument_note` | Synthesizes a procedural single-note PCM WAV file for any universal instrument with configurable sampleRate, resonanceFactor, harmonic brightness, and microtonal customization. | <code>{"type":"object","required":["instrumentId","outputWavPath"],"properties":{"instrumentId":{"type":"string"},"midiNote":{"type":"integer","minimum":0,"maximum":127},"frequencyHz":{"type":"number","exclusiveMinimum":0},"durationSeconds":{"type":"number","minimum":0.05,"maximum":15.0,"default":1.0},"velocity":{"type":"number","minimum":0.0,"maximum":1.0,"default":0.8},"sampleRate":{"type":"integer","minimum":8000,"maximum":192000,"default":44100},"outputWavPath":{"type":"string","description":"Relative or workspace-contained path where the 16-bit PCM WAV will be written."},"customization":{"type":"object","description":"Optional customization overrides (referencePitchA4, temperamentId, detuningPresetId, attackMultiplier, sustainMultiplier, harmonicBrightness, resonanceFactor)."}}}</code> |
| `tunner_synthesize_instrument_phrase` | Synthesizes a canonical or custom musical phrase into a 16-bit PCM WAV file using ProceduralInstrumentSynthesizer with full timbral and microtonal customization. | <code>{"type":"object","required":["instrumentId","outputWavPath"],"properties":{"instrumentId":{"type":"string"},"phraseId":{"type":"string","description":"Canonical phrase ID (major_arpeggio, bach_prelude, andean_pentatonic, funk_bassline, maqam_bayati_stanza)."},"customNotes":{"type":"array","items":{"type":"object","required":["midiNote","durationTicks"],"properties":{"midiNote":{"type":"integer","minimum":0,"maximum":127},"durationTicks":{"type":"integer","minimum":1},"velocity":{"type":"number","minimum":0.0,"maximum":1.0},"isRest":{"type":"boolean"}}}},"bpm":{"type":"integer","minimum":20,"maximum":300},"sampleRate":{"type":"integer","minimum":8000,"maximum":192000,"default":44100},"outputWavPath":{"type":"string"},"customization":{"type":"object"}}}</code> |
| `tunner_detect_instrument_from_signature` | Classifies the most likely musical instrument from an acoustic spectral signature (fundamental Hz, clarity, 8 overtone amplitudes, spectral centroid) using SmartInstrumentDetector. | <code>{"type":"object","required":["fundamentalFrequencyHz","clarity","overtoneAmplitudes","spectralCentroidHz"],"properties":{"fundamentalFrequencyHz":{"type":"number","minimum":20.0},"clarity":{"type":"number","minimum":0.0,"maximum":1.0},"overtoneAmplitudes":{"type":"array","items":{"type":"number","minimum":0.0},"minItems":1,"maxItems":8},"spectralCentroidHz":{"type":"number","minimum":0.0},"limit":{"type":"integer","minimum":1,"maximum":9,"default":3},"minimumConfidence":{"type":"number","minimum":0.0,"maximum":1.0,"default":0.75}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://catalog/instruments` | Unified Universal Instrument Catalog | `application/json` | Complete unified catalog of 40+ universal instruments with Hornbostel-Sachs taxonomy, acoustic ranges, transpositions, timbral profiles, and legacy profile mappings. |
| `tunner://catalog/taxonomy` | Hornbostel-Sachs Instrument Taxonomy | `application/json` | Formal Hornbostel-Sachs taxonomy (6 categories and 14 subfamilies) with instrument counts per branch. |
| `tunner://catalog/detuning-presets` | Microtonal Detuning Presets | `application/json` | Canonical per-note and per-string microtonal detuning presets (standard, honky-tonk, Railsback stretch, 12-string shimmer, Maqam quarter-tone). |
| `tunner://catalog/phrases` | Canonical Musical Phrases Catalog | `application/json` | Canonical musical phrases for procedural timbral calibration, synthesis testing, and ethnomusicology demos. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `tunner_orchestration_range_audit` | Audits a multi-instrument arrangement against physical instrument tessituras and derives written parts for transposing instruments. | <code>[{"name":"ensemble","description":"Comma-separated list of instruments in the arrangement (e.g. flute, bb_clarinet, f_horn, cello).","required":false},{"name":"pieceTitle","description":"Optional title of the score or arrangement being audited.","required":false}]</code> |
| `tunner_microtonal_ethnomusicology_lab` | Configures and synthesizes a traditional or microtonal phrase (e.g. Maqam Bayati, Andean Charango, Kora, Sitar) with historical temperaments and per-note detuning. | <code>[{"name":"tradition","description":"Musical tradition or system (e.g. Maqam Bayati, Andean Pentatonic, Baroque Vallotti).","required":false},{"name":"instrumentId","description":"Target universalId or legacyProfileId.","required":false},{"name":"phraseId","description":"Canonical phrase ID from tunner://catalog/phrases.","required":false}]</code> |
| `tunner_timbral_identification_diagnostic` | Classifies an acoustic instrument from spectral metrics and provides tessitura, tuning, and transposition guidance. | <code>[{"name":"fundamentalHz","description":"Measured fundamental frequency in Hz.","required":false},{"name":"context","description":"Optional recording context or acoustic notes.","required":false}]</code> |

## 5.11 Módulo `guitar`

Herramientas de guitarra, acordes, voicings y material de práctica.

**Fuente:** [`lib/mcp/modules/guitar_mcp_module.dart`](../../lib/mcp/modules/guitar_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `guitar.get_chord_voicing` | Resolves fret positions, MIDI notes, frequencies (Hz), and note names for a guitar chord under a tuning and capo. | <code>{"type":"object","properties":{"chord":{"type":"string","description":"Chord symbol (e.g., C, G, Am, F, Em, D, B7)."},"tuning":{"type":"string","description":"Tuning id: standard, dropD, dadgad, or openG (default: standard)."},"capo":{"type":"integer","description":"Capo fret offset from 0 to 12 (default: 0)."}},"required":["chord"],"additionalProperties":false}</code> |
| `guitar.strum_to_score` | Converts a guitar chord progression into valid MeasureEntity JSON measures for Tunner ScoreViewer. | <code>{"type":"object","properties":{"chords":{"type":"array","items":{"type":"string"},"description":"Ordered list of chord symbols."},"tuning":{"type":"string","description":"Tuning id (default: standard)."},"capo":{"type":"integer","description":"Capo fret offset 0..12 (default: 0)."},"pattern":{"type":"string","description":"Strum pattern: downStrum, upStrum, arpeggioPima, or folkBallad."},"timeSignature":{"type":"string","description":"Time signature such as 4/4, 3/4, or 2/4."}},"required":["chords"],"additionalProperties":false}</code> |
| `guitar.synthesize_chord_wav` | Synthesizes an offline 16-bit mono WAV strum of a guitar chord and returns base64 WAV + acoustic stats. | <code>{"type":"object","properties":{"chord":{"type":"string"},"tuning":{"type":"string"},"capo":{"type":"integer"},"strumDelayMs":{"type":"number"},"durationMs":{"type":"integer"},"sampleRate":{"type":"integer"},"upstroke":{"type":"boolean"}},"required":["chord"],"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://guitar/chords` | Guitar Studio Chord Library | `application/json` | Standard guitar chord voicings, supported alternate tunings, and strum/arpeggio patterns. |

## 5.12 Módulo `piano`

Herramientas de piano, acordes, voicings y material de práctica.

**Fuente:** [`lib/mcp/modules/piano_mcp_module.dart`](../../lib/mcp/modules/piano_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `piano.get_chord_voicing` | Resolves left-hand bass and right-hand triad/7th MIDI notes, Hz, and solfege names. | <code>{"type":"object","properties":{"chord":{"type":"string"},"baseOctave":{"type":"integer"},"inversion":{"type":"string"}},"required":["chord"],"additionalProperties":false}</code> |
| `piano.comp_to_score` | Converts a piano chord progression into valid Grand Staff MeasureEntity JSON. | <code>{"type":"object","properties":{"chords":{"type":"array","items":{"type":"string"}},"baseOctave":{"type":"integer"},"inversion":{"type":"string"},"pattern":{"type":"string"},"timeSignature":{"type":"string"}},"required":["chords"],"additionalProperties":false}</code> |
| `piano.synthesize_chord_wav` | Synthesizes an offline 16-bit mono WAV piano chord and returns base64 WAV + RMS. | <code>{"type":"object","properties":{"chord":{"type":"string"},"baseOctave":{"type":"integer"},"inversion":{"type":"string"},"durationMs":{"type":"integer"},"sampleRate":{"type":"integer"}},"required":["chord"],"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://piano/chords` | Smart Piano Chord Library | `application/json` | Supported piano chords, inversions, and accompaniment patterns. |

## 5.13 Módulo `bass`

Herramientas de bajo, afinaciones, grooves y generación de material musical.

**Fuente:** [`lib/mcp/modules/bass_mcp_module.dart`](../../lib/mcp/modules/bass_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `bass.get_scale_positions` | Resolves root, third, fifth, and octave bass MIDI notes and Hz for a chord. | <code>{"type":"object","properties":{"chord":{"type":"string"},"tuning":{"type":"string"}},"required":["chord"],"additionalProperties":false}</code> |
| `bass.groove_to_score` | Converts a bass chord progression into valid bass-clef MeasureEntity JSON. | <code>{"type":"object","properties":{"chords":{"type":"array","items":{"type":"string"}},"tuning":{"type":"string"},"pattern":{"type":"string"},"timeSignature":{"type":"string"}},"required":["chords"],"additionalProperties":false}</code> |
| `bass.synthesize_groove_wav` | Synthesizes an offline 16-bit mono WAV bass groove and returns base64 WAV + RMS. | <code>{"type":"object","properties":{"chord":{"type":"string"},"tuning":{"type":"string"},"pattern":{"type":"string"},"durationMs":{"type":"integer"},"sampleRate":{"type":"integer"}},"required":["chord"],"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://bass/grooves` | Smart Bass Tunings & Grooves | `application/json` | Supported bass chord roots, tunings, and groove patterns. |

## 5.14 Módulo `drums`

Kit, patrones y operaciones de batería para composición y práctica.

**Fuente:** [`lib/mcp/modules/drums_mcp_module.dart`](../../lib/mcp/modules/drums_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `drums.get_groove_pattern` | Returns the 16-step drum grid for a built-in groove preset. | <code>{"type":"object","properties":{"preset":{"type":"string"}},"required":["preset"],"additionalProperties":false}</code> |
| `drums.pattern_to_score` | Converts a drum groove preset into valid rhythmic MeasureEntity JSON. | <code>{"type":"object","properties":{"preset":{"type":"string"},"bars":{"type":"integer"},"timeSignature":{"type":"string"}},"required":["preset"],"additionalProperties":false}</code> |
| `drums.synthesize_pattern_wav` | Synthesizes an offline 16-bit mono WAV drum bar at BPM and returns base64 WAV + RMS. | <code>{"type":"object","properties":{"preset":{"type":"string"},"bpm":{"type":"number"},"sampleRate":{"type":"integer"}},"required":["preset"],"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://drums/kit` | Drums Kit & Groove Presets | `application/json` | Standard 6-piece drum kit GM MIDI map and built-in 16-step groove presets. |

## 5.15 Módulo `ensemble_studios`

Estudios multiinstrumento y mezcla de pistas/stems para arreglos.

**Fuente:** [`lib/mcp/modules/ensemble_studios_mcp_module.dart`](../../lib/mcp/modules/ensemble_studios_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `ensemble_studios.list_instruments` | Lists all 10 interactive GarageBand-style studios available in Tunner. | <code>{"type":"object","properties":{},"additionalProperties":false}</code> |
| `ensemble_studios.play_to_score` | Converts a chord progression into valid MeasureEntity JSON for any extended simulable studio. | <code>{"type":"object","properties":{"instrument":{"type":"string"},"chords":{"type":"array","items":{"type":"string"}},"articulation":{"type":"string"}},"required":["instrument","chords"],"additionalProperties":false}</code> |
| `ensemble_studios.synthesize_wav` | Synthesizes offline 16-bit mono WAV audio for an extended simulable studio. | <code>{"type":"object","properties":{"instrument":{"type":"string"},"chord":{"type":"string"},"articulation":{"type":"string"},"durationMs":{"type":"integer"},"sampleRate":{"type":"integer"}},"required":["instrument"],"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://ensemble_studios/catalog` | Extended Simulable Instrument Studios Catalog | `application/json` | Profiles, default octaves, articulations, and acoustic parameters for Tunner 6 extended studios. |

## 5.16 Módulo `alexandria`

Biblioteca musical offline; secuencias, extracción de riffs y codecs de audio/símbolos.

**Fuente:** [`lib/mcp/modules/alexandria_library_mcp_module.dart`](../../lib/mcp/modules/alexandria_library_mcp_module.dart)  
**Primitivas:** 3 tools, 1 resources, 0 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `alexandria.get_riff_tracks` | Materializes a quick 4-instrument riff/track bundle (guitar, piano, bass, drums) from an Alexandria song ID or custom chord progression. | <code>{"type":"object","properties":{"songId":{"type":"string"},"chords":{"type":"array","items":{"type":"string"}},"bpm":{"type":"number"}},"additionalProperties":false}</code> |
| `alexandria.compress_song` | Compresses an Alexandria song preset using SymbolicSequenceCodec (TALX) and verifies lossless roundtrip. | <code>{"type":"object","properties":{"songId":{"type":"string"}},"required":["songId"],"additionalProperties":false}</code> |
| `alexandria.compress_pcm_lossless` | Synthesizes or accepts PCM16 samples, compresses them bit-exact via LinearSequencePcmCodec (TSEQ), and verifies zero-loss roundtrip. | <code>{"type":"object","properties":{"chord":{"type":"string"},"durationMs":{"type":"integer"},"sampleRate":{"type":"integer"}},"additionalProperties":false}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://alexandria/catalog` | Alexandria Sequence Music Library Catalog | `application/json` | Built-in compressed multi-instrument songs and quick studio riff presets. |

## 5.17 Módulo `ear_training`

Entrenamiento auditivo, ejercicios adaptativos, evaluación de respuesta y repetición espaciada.

**Fuente:** [`lib/mcp/modules/ear_training_mcp_module.dart`](../../lib/mcp/modules/ear_training_mcp_module.dart)  
**Primitivas:** 10 tools, 5 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_ear_training_configure` | Configures the headless BlindEarTrainerEngine session parameters (intervals, direction, Just Intonation, base frequency range, or preset). | <code>{"type":"object","properties":{"preset":{"type":"string","enum":["beginner","full"],"description":"Optional preset configuration."},"activeIntervals":{"type":"array","items":{"type":"string"},"description":"List of MusicalInterval names (e.g., majorThird, perfectFifth) or shortNames (e.g., 3M, 5J)."},"onlyAscending":{"type":"boolean"},"useJustIntonation":{"type":"boolean"},"minBaseFrequencyHz":{"type":"number"},"maxBaseFrequencyHz":{"type":"number"},"resetSession":{"type":"boolean","default":false,"description":"When true, resets streak, score, and history."}}}</code> |
| `tunner_ear_training_next_question` | Generates the next ear-training interval question, prioritizing due items from EbbinghausSpacedRepetitionEngine when enabled. | <code>{"type":"object","properties":{"prioritizeEbbinghausDue":{"type":"boolean","default":true,"description":"Prioritize due intervals with lowest cognitive retention R(t)."},"blindMode":{"type":"boolean","default":false,"description":"When true, omits correctOptionIndex from response."},"targetRetention":{"type":"number","default":0.9}}}</code> |
| `tunner_ear_training_submit_choice` | Submits an explicit interval choice for the current ear-training question and synchronizes the outcome with EbbinghausSpacedRepetitionEngine. | <code>{"type":"object","required":["selectedInterval"],"properties":{"selectedInterval":{"type":"string","description":"MusicalInterval enum name or shortName (e.g., perfectFifth, 5J)."},"responseTimeMs":{"type":"integer","default":1200},"centsDeviation":{"type":"number","default":0.0},"hasAcousticCents":{"type":"boolean","default":true}}}</code> |
| `tunner_ear_training_submit_sung_pitch` | Evaluates a sung or played pitch frequency against the current ear-training question, optionally applying the 3-sample vocal stability window, and syncs with Ebbinghaus. | <code>{"type":"object","required":["sungFrequencyHz"],"properties":{"sungFrequencyHz":{"type":"number","description":"Detected sung or played frequency in Hz."},"responseTimeMs":{"type":"integer","default":1800},"useStabilityFilter":{"type":"boolean","default":false,"description":"When true, feeds ingestSungFrequencySample() requiring 3 consecutive stable samples."}}}</code> |
| `tunner_generate_exercise` | Generates a deterministic conservatory technical exercise (scale, arpeggio, thirds, long tones) via AlgorithmicExerciseGenerator. | <code>{"type":"object","required":["rootNote","type"],"properties":{"rootNote":{"type":"string","description":"Starting root note in solfege or scientific pitch (e.g., Do4, C4, Fa#4)."},"type":{"type":"string","enum":["majorScale","naturalMinorScale","harmonicMinorScale","melodicMinorScale","pentatonicScale","majorArpeggio","minorArpeggio","thirdsIntervals","longTones"]},"rhythm":{"type":"string","enum":["quarter","eighth","sixteenth","half","whole"],"default":"quarter"},"bpm":{"type":"integer","default":80},"loadIntoActiveScore":{"type":"boolean","default":false,"description":"When true, sets the generated HierarchicalScore as ctx.facade.activeScore."}}}</code> |
| `tunner_adapt_lesson_to_instrument` | Adapts a curated GuidedLessonEntity to a target instrument tessitura, transposition, and acoustic family biomechanics via InstrumentPedagogyAdapterEngine. | <code>{"type":"object","required":["lessonId","instrumentId"],"properties":{"lessonId":{"type":"string","description":"Curated lesson identifier (e.g., lesson_01_master_notes)."},"instrumentId":{"type":"string","description":"InstrumentProfileEntity id (e.g., flute, bb_trumpet, violin, voice)."}}}</code> |
| `tunner_guided_lesson_start` | Starts a guided lesson evaluation session in GuidedLessonEvaluator from a curated lessonId or customLesson payload, with optional instrument adaptation and custom cents tolerance. | <code>{"type":"object","properties":{"lessonId":{"type":"string","description":"Curated lesson ID from CuratedGuidedLessons."},"customLesson":{"type":"object","description":"Custom GuidedLessonEntity JSON payload."},"instrumentId":{"type":"string","description":"Optional InstrumentProfileEntity ID to adapt tessitura and tips."},"customToleranceCents":{"type":"number","description":"Optional tolerance override in cents (e.g., from active learner profile)."}}}</code> |
| `tunner_guided_lesson_evaluate_sample` | Feeds a real-time or simulated pitch sample into GuidedLessonEvaluator and returns updated sustain progress and step/lesson completion status. | <code>{"type":"object","required":["frequencyHz","cents","detectedNoteName","deltaSeconds"],"properties":{"frequencyHz":{"type":"number"},"cents":{"type":"number"},"detectedNoteName":{"type":"string"},"deltaSeconds":{"type":"number"}}}</code> |
| `tunner_tasks_search` | Searches and filters the TaskCatalogIndex by free-text query, domain, level, status, instrumentId, or multi-tool synergy flag. | <code>{"type":"object","properties":{"query":{"type":"string"},"domain":{"type":"string","description":"TaskDomain code (EAR, RHY, PCH, SGT, HRM, TEC) or enum name."},"level":{"type":"integer","description":"TaskLevel numeric value (1..5)."},"status":{"type":"string","description":"TaskCompletionStatus id (not_started, in_progress, completed, mastered)."},"instrumentId":{"type":"string"},"multiToolOnly":{"type":"boolean","default":false},"limit":{"type":"integer","default":20}}}</code> |
| `tunner_tasks_get_by_code` | Retrieves full details of a pedagogical task by its canonical TTC code (e.g., EAR.01.INTV.001), including steps and multi-tool interconnection links. | <code>{"type":"object","required":["code"],"properties":{"code":{"type":"string","description":"Canonical TTC code in [DOM].[LVL].[SUB].[SEQ] format."}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://ear-training/intervals` | Canonical Musical Intervals Catalog | `application/json` | Catalog of all 13 chromatic MusicalInterval entries with 12-EDO and Just Intonation ratios and cents. |
| `tunner://ear-training/session/state` | Active Ear Training Session State | `application/json` | Live state and performance metrics of the active BlindEarHeadlessSessionController. |
| `tunner://lessons/curated` | Curated Guided Lessons Catalog | `application/json` | Complete catalog of curated interactive guided lessons (CuratedGuidedLessons.all). |
| `tunner://lessons/session/progress` | Active Guided Lesson Progress | `application/json` | Real-time progress state of the active GuidedLessonEvaluator session. |
| `tunner://tasks/catalog` | Pedagogical Task Taxonomy Catalog (TTC) | `application/json` | Complete in-memory TaskCatalogIndex ordered by canonical TTC code ([DOM].[LVL].[SUB].[SEQ]). |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `adaptive_ear_training_session` | Conducts an adaptive ear-training session driven by Ebbinghaus spaced repetition due items. | <code>[{"name":"questionCount","description":"Target number of questions in the session (default 10).","required":false},{"name":"focusCategory","description":"Optional focus intervals or preset (beginner/full).","required":false}]</code> |
| `instrument_calibrated_warmup_generator` | Builds a personalized warmup routine calibrated to the student instrument and active learner profile. | <code>[{"name":"instrumentId","description":"Target instrument ID (e.g., flute, bb_trumpet, violin, voice).","required":false},{"name":"rootNote","description":"Root note for the technical warmup (e.g., Do4, Sol3).","required":false},{"name":"bpm","description":"Starting tempo in BPM (default 72).","required":false}]</code> |
| `ttc_curriculum_navigator` | Recommends the next conservatory curriculum task from TaskCatalogIndex based on domain, level, and weaknesses. | <code>[{"name":"domain","description":"Target TTC domain (EAR, RHY, PCH, SGT, HRM, TEC).","required":false},{"name":"level","description":"Target difficulty level (1..5).","required":false},{"name":"instrumentId","description":"Optional instrument ID filter.","required":false}]</code> |

## 5.18 Módulo `pedagogy_eval`

Lecciones guiadas, perfiles pedagógicos, evaluación y generación de reportes/certificados.

**Fuente:** [`lib/mcp/modules/pedagogy_eval_mcp_module.dart`](../../lib/mcp/modules/pedagogy_eval_mcp_module.dart)  
**Primitivas:** 9 tools, 5 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_ebbinghaus_submit_answer` | Records an ear-training answer in EbbinghausSpacedRepetitionEngine and recalculates stability, ease factor, and next review date. | <code>{"type":"object","required":["itemId","isCorrect","centsError","responseTimeSeconds"],"properties":{"itemId":{"type":"string"},"isCorrect":{"type":"boolean"},"centsError":{"type":"number"},"responseTimeSeconds":{"type":"number"},"timestamp":{"type":"string","description":"Optional ISO-8601 evaluation timestamp."}}}</code> |
| `tunner_ebbinghaus_add_item` | Adds or updates a custom EarTrainingItemEntity in the EbbinghausSpacedRepetitionEngine bank. | <code>{"type":"object","required":["id","name","category","semitones","centsDeviation"],"properties":{"id":{"type":"string"},"name":{"type":"string"},"category":{"type":"string","enum":["interval","chord","microtone","pitch"]},"semitones":{"type":"number"},"centsDeviation":{"type":"number"}}}</code> |
| `tunner_pedagogy_set_active_profile` | Switches the active LearnerProfileEntity by preset name (child, adult, conservatory) or custom JSON profile. | <code>{"type":"object","properties":{"preset":{"type":"string","enum":["child","adult","conservatory"]},"customProfile":{"type":"object","description":"Custom LearnerProfileEntity JSON object."}}}</code> |
| `tunner_evaluate_vocal_stability` | Evaluates sustained vocal phonation series (frequenciesHz and amplitudes) for cents deviation, jitter%, shimmer%, vibrato rate/depth, overall score, and SHA-256 verification hash. | <code>{"type":"object","required":["frequenciesHz","amplitudes","targetFrequencyHz"],"properties":{"frequenciesHz":{"type":"array","items":{"type":"number"}},"amplitudes":{"type":"array","items":{"type":"number"}},"targetFrequencyHz":{"type":"number"},"analysisFrameRateHz":{"type":"number","default":50.0},"evaluationId":{"type":"string"}}}</code> |
| `tunner_scaffolding_evaluate_note` | Runs AdaptiveScaffoldingEngine.evaluateNote() to compute effective tolerance (with fade-out), biomechanical cues, motivational feedback, and BPM adjustment suggestions. | <code>{"type":"object","required":["centsDeviation"],"properties":{"centsDeviation":{"type":"number"},"profile":{"description":"Optional preset string (\"child\", \"adult\", \"conservatory\") or LearnerProfileEntity JSON object. Defaults to active profile."},"consecutiveSuccesses":{"type":"integer","default":0},"consecutiveErrors":{"type":"integer","default":0}}}</code> |
| `tunner_practice_evaluate_session` | Evaluates a full practice session note-by-note against expected score notes via PracticeEvaluatorService and produces a multidimensional PracticeReportEntity. | <code>{"type":"object","required":["songTitle","notes"],"properties":{"songTitle":{"type":"string"},"instrumentName":{"type":"string","default":"Instrumento Estandar"},"toleranceCents":{"type":"number","description":"Cents tolerance window (defaults to active learner profile tolerance)."},"notes":{"type":"array","items":{"type":"object","required":["expectedNoteName","detectedNoteName","detectedFrequency","detectedCents","timingDeltaMs"],"properties":{"expectedNoteName":{"type":"string"},"soundingExpectedNoteName":{"type":"string"},"isRest":{"type":"boolean","default":false},"startTick":{"type":"integer","default":0},"durationTicks":{"type":"integer","default":4},"detectedNoteName":{"type":"string"},"detectedFrequency":{"type":"number"},"detectedCents":{"type":"number"},"timingDeltaMs":{"type":"integer"},"sustainRatio":{"type":"number","default":1.0}}}},"previousSession":{"type":"object","description":"Optional previous PracticeReportEntity JSON for trend analysis."}}}</code> |
| `tunner_pedagogy_aggregate_session_report` | Aggregates a PracticeReportEntity and optional spectral/vocal telemetry into a canonical PedagogicalSessionData JSON report via PedagogicalSessionAggregator. | <code>{"type":"object","properties":{"sessionTitle":{"type":"string"},"useLatestPracticeReport":{"type":"boolean","default":true},"practiceReport":{"type":"object","description":"Optional PracticeReportEntity JSON overriding the latest cached report."},"durationSeconds":{"type":"integer","default":0},"spectralCentroidHz":{"type":"number","default":0.0},"thdPercentage":{"type":"number","default":0.0},"harmonicRatios":{"type":"array","items":{"type":"number"}},"rhythmMeanBpm":{"type":"number","default":120.0},"includeVocalEvaluation":{"type":"boolean","default":true}}}</code> |
| `tunner_export_vocal_certificate_pdf` | Generates a Pure Dart ISO 32000-1 PDF 1.4 vocal stability certificate with SHA-256 verification seal and writes it inside the workspace. | <code>{"type":"object","required":["studentName","outputPath"],"properties":{"studentName":{"type":"string"},"evaluation":{"type":"object","description":"VocalEvaluationResult JSON (optional when tunner_evaluate_vocal_stability was already called)."},"outputPath":{"type":"string","description":"Workspace-contained destination path for the PDF file."}}}</code> |
| `tunner_export_pedagogical_report_pdf` | Compiles a Pure Dart ISO 32000-1 PDF 1.4 analytical pedagogical report (and optional conservatory certificate page) and writes it inside the workspace. | <code>{"type":"object","required":["outputPath"],"properties":{"session":{"type":"object","description":"PedagogicalSessionData JSON. If omitted, auto-aggregates from latest PracticeReportEntity or sample data."},"config":{"type":"object","description":"Optional PedagogicalReportConfig JSON."},"outputPath":{"type":"string","description":"Workspace-contained destination path for the PDF file."}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://pedagogy/ebbinghaus/bank` | Ebbinghaus Spaced Repetition Bank | `application/json` | Complete state of all spaced repetition items with current cognitive retention R(t) and due status. |
| `tunner://pedagogy/ebbinghaus/due` | Ebbinghaus Due Review Queue | `application/json` | Prioritized queue of due ear-training items ordered from lowest to highest cognitive retention R(t). |
| `tunner://pedagogy/profiles/presets` | Learner Profile Presets | `application/json` | Official adaptive learner profile presets (childPlayful, adultDeliberate, conservatoryMastery). |
| `tunner://pedagogy/profiles/active` | Active Learner Profile | `application/json` | Currently active LearnerProfileEntity governing cents tolerance, feedback style, and scaffolding fade-out. |
| `tunner://practice/reports/latest` | Latest Practice Evaluation Report | `application/json` | Most recent PracticeReportEntity generated in the headless session, including per-note evaluations and critical notes. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `conservatory_vocal_exam_and_certification` | Conducts a formal sustained-note vocal stability exam, issues clinical-acoustic feedback, and generates a SHA-256 sealed PDF certificate. | <code>[{"name":"studentName","description":"Full name of the examinee for the certificate.","required":false},{"name":"targetFrequencyHz","description":"Target sustained pitch in Hz (e.g., 440.0 for A4).","required":false}]</code> |
| `deliberate_practice_post_mortem` | Analyzes a completed score practice session to diagnose rushing/dragging tendencies, critical notes, and corrective drills. | <code>[{"name":"songTitle","description":"Title of the practiced piece or study.","required":false},{"name":"studentName","description":"Student name for the final PDF report.","required":false}]</code> |
| `ebbinghaus_daily_review_planner` | Plans and tracks a daily ear-training review session prioritized by Ebbinghaus cognitive retention. | <code>[{"name":"maxItems","description":"Maximum number of due items to schedule (default 5).","required":false}]</code> |

## 5.19 Módulo `vault_recorder`

Vault de medios, clips multipista, persistencia de catálogo y comparación de tomas.

**Fuente:** [`lib/mcp/modules/vault_recorder_mcp_module.dart`](../../lib/mcp/modules/vault_recorder_mcp_module.dart)  
**Primitivas:** 13 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_vault_import_file` | Imports a local WAV, MIDI, MusicXML, ABC, or .tunner.json file from the workspace into the Media Vault catalog. | <code>{"type":"object","properties":{"file_path":{"type":"string"}},"required":["file_path"]}</code> |
| `tunner_vault_search_assets` | Searches Media Vault assets by optional text query and MediaAssetKind filter. | <code>{"type":"object","properties":{"query":{"type":"string"},"kind":{"type":"string","enum":["audioTrack","stem","sheetMusic","midiSequence","practiceRecording","djSessionPreset"]}}}</code> |
| `tunner_vault_remove_asset` | Removes an asset from the Media Vault catalog and strips clips referencing it from the timeline. | <code>{"type":"object","properties":{"asset_id":{"type":"string"}},"required":["asset_id"]}</code> |
| `tunner_vault_place_clip` | Places a catalog asset onto a timeline track at start_ms with optional beatgrid quantization. | <code>{"type":"object","properties":{"asset_id":{"type":"string"},"track_id":{"type":"string"},"start_ms":{"type":"integer","minimum":0},"quantize":{"type":"boolean"},"custom_clip_id":{"type":"string"}},"required":["asset_id","track_id","start_ms"]}</code> |
| `tunner_vault_move_clip` | Moves an existing clip on a timeline track to a new start position in milliseconds. | <code>{"type":"object","properties":{"track_id":{"type":"string"},"clip_id":{"type":"string"},"new_start_ms":{"type":"integer","minimum":0}},"required":["track_id","clip_id","new_start_ms"]}</code> |
| `tunner_vault_remove_clip` | Removes a clip from a timeline track. | <code>{"type":"object","properties":{"track_id":{"type":"string"},"clip_id":{"type":"string"}},"required":["track_id","clip_id"]}</code> |
| `tunner_vault_set_track_state` | Updates mute and solo state for a timeline track and returns its audibility. | <code>{"type":"object","properties":{"track_id":{"type":"string"},"is_muted":{"type":"boolean"},"is_solo":{"type":"boolean"},"toggle_mute":{"type":"boolean"},"toggle_solo":{"type":"boolean"}},"required":["track_id"]}</code> |
| `tunner_vault_export_timeline` | Exports the current timeline arrangement in wavMixdown, cueSheet, tunnerBundleJson, midi, musicXml, or abcNotation format to a sandboxed file path. | <code>{"type":"object","properties":{"format":{"type":"string","enum":["wavMixdown","cueSheet","tunnerBundleJson","midi","musicXml","abcNotation"]},"output_path":{"type":"string"}},"required":["format","output_path"]}</code> |
| `tunner_vault_persist_catalog` | Persists the Media Vault catalog and timeline arrangement snapshot to a JSON file inside the workspace. | <code>{"type":"object","properties":{"output_path":{"type":"string"},"include_raw_bytes":{"type":"boolean"}},"required":["output_path"]}</code> |
| `tunner_vault_load_catalog` | Restores the Media Vault catalog and timeline arrangement from a previously persisted JSON file inside the workspace. | <code>{"type":"object","properties":{"file_path":{"type":"string"}},"required":["file_path"]}</code> |
| `tunner_recorder_analyze_wav_take` | Analyzes a local WAV file offline (without microphone) using NSDF pitch contour tracking and FFT spectral centroid estimation, producing a PracticeTakeEntity. | <code>{"type":"object","properties":{"file_path":{"type":"string"},"take_name":{"type":"string"},"take_id":{"type":"string"},"add_to_session":{"type":"boolean"},"bpm":{"type":"integer","minimum":20,"maximum":300}},"required":["file_path","take_name"]}</code> |
| `tunner_recorder_compare_takes` | Compares two analyzed practice takes in the active session using SpectralComparatorService to compute pitch stability delta, in-tune percentages, spectral centroid delta, and pedagogical diagnosis. | <code>{"type":"object","properties":{"take_a_id":{"type":"string"},"take_b_id":{"type":"string"},"time_step_ms":{"type":"integer","minimum":10,"maximum":500},"include_points":{"type":"boolean"}},"required":["take_a_id","take_b_id"]}</code> |
| `tunner_recorder_manage_session_take` | Updates gain, mute, solo, or A/B comparison selection for a take inside the active multi-track practice session. | <code>{"type":"object","properties":{"take_id":{"type":"string"},"gain":{"type":"number","minimum":0.0,"maximum":2.0},"is_muted":{"type":"boolean"},"is_solo":{"type":"boolean"},"select_as_take_a":{"type":"boolean"},"select_as_take_b":{"type":"boolean"}},"required":["take_id"]}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://vault/assets` | Media Vault Assets Catalog | `application/json` | Indexed media assets in the Multimedia Vault (metadata only, without rawBytesBase64). |
| `tunner://vault/timeline` | Media Vault Multi-Track Timeline | `application/json` | Current multi-track timeline arrangement including tracks, clips, mute/solo state, beatgrid, and total duration. |
| `tunner://recorder/history` | Practice Recorder History | `application/json` | History of analyzed and registered practice recordings with duration and BPM metadata. |
| `tunner://recorder/session` | Multi-Track Practice Session | `application/json` | Active multi-track practice session with analyzed takes, pitch deviation averages, spectral centroids, and A/B selection. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `vault_arrange_and_export_mix` | Inspects Media Vault assets, arranges harmonically compatible clips on the timeline without collisions, and exports WAV mixdown and CUE sheet. | <code>[{"name":"arrangement_goal","description":"Target arrangement structure or mood.","required":true},{"name":"output_prefix","description":"Optional workspace filename prefix for exports (default vault_mix).","required":false}]</code> |
| `practice_take_diagnostic_coach` | Analyzes two student WAV takes offline, runs spectral and intonation comparison, and produces a technical practice correction plan. | <code>[{"name":"take_a_path","description":"Workspace WAV path for baseline Take A.","required":true},{"name":"take_b_path","description":"Workspace WAV path for follow-up Take B.","required":true},{"name":"instrument","description":"Optional instrument or vocal register context.","required":false}]</code> |

## 5.20 Módulo `project_library`

Proyectos, presets, biblioteca offline, canciones y preparación de arreglos minus-one.

**Fuente:** [`lib/mcp/modules/project_library_mcp_module.dart`](../../lib/mcp/modules/project_library_mcp_module.dart)  
**Primitivas:** 9 tools, 5 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_project_save` | Saves a binary .tunner project package safely inside the workspace directory, embedding the active score and modular rack configuration. | <code>{"type":"object","required":["relativePath"],"properties":{"relativePath":{"type":"string"},"projectName":{"type":"string"},"author":{"type":"string"},"masterBpm":{"type":"number","minimum":20.0,"maximum":300.0},"referenceA4Hz":{"type":"number","minimum":350.0,"maximum":500.0},"musicalKey":{"type":"string"},"notes":{"type":"string"}}}</code> |
| `tunner_project_load` | Loads a binary .tunner project package from the workspace directory, updates active project state, and optionally loads its first embedded score. | <code>{"type":"object","required":["relativePath"],"properties":{"relativePath":{"type":"string"},"loadFirstScore":{"type":"boolean"}}}</code> |
| `tunner_tool_preset_save` | Saves a modular tool preset (.tnt) safely inside the workspace directory. | <code>{"type":"object","required":["relativePath","moduleTypeCode","customTitle"],"properties":{"relativePath":{"type":"string"},"moduleTypeCode":{"type":"string"},"customTitle":{"type":"string"},"defaultViewMode":{"type":"string"},"isPoweredOn":{"type":"boolean"},"toolParameters":{"type":"object"}}}</code> |
| `tunner_tool_preset_load` | Loads a modular tool preset (.tnt) safely from the workspace directory. | <code>{"type":"object","required":["relativePath"],"properties":{"relativePath":{"type":"string"}}}</code> |
| `tunner_library_load_song` | Loads a curated song package by songId into the active MCP session and updates the active score. | <code>{"type":"object","required":["songId"],"properties":{"songId":{"type":"string"}}}</code> |
| `tunner_song_decompose` | Parses melodyNotation and decomposes a song into Lead, Harmony/Piano, Bass, and Rhythm stems using SongDecomposerService. | <code>{"type":"object","required":["title","bpm","timeSignature","melodyNotation"],"properties":{"title":{"type":"string"},"composer":{"type":"string"},"bpm":{"type":"integer","minimum":20,"maximum":300},"timeSignature":{"type":"string"},"melodyNotation":{"type":"string"},"includeLead":{"type":"boolean"},"includePiano":{"type":"boolean"},"includeBass":{"type":"boolean"},"includeRhythm":{"type":"boolean"},"isMinorMode":{"type":"boolean"},"mergeStems":{"type":"boolean","description":"When true (default), merges all generated stems into ScoreSession as exportable staves/parts."}}}</code> |
| `tunner_song_adapt_instrument` | Adapts the active song/score (or a curated songId) to a target instrument tessitura from InstrumentProfileEntity.standardInstruments. | <code>{"type":"object","required":["instrumentId"],"properties":{"songId":{"type":"string"},"instrumentId":{"type":"string"}}}</code> |
| `tunner_minus_one_configure` | Configures a Minus-One practice ensemble session for the active song, detecting and muting/attenuating the user instrument track. | <code>{"type":"object","required":["activeInstrumentId"],"properties":{"activeInstrumentId":{"type":"string"},"muteUserTrack":{"type":"boolean"},"guideVolume":{"type":"number","minimum":0.0,"maximum":1.0}}}</code> |
| `tunner_minus_one_restore` | Restores the full ensemble mixer by unmuting userTrackId and setting its volume back to standardVolume. | <code>{"type":"object","required":["userTrackId"],"properties":{"userTrackId":{"type":"string"},"standardVolume":{"type":"number","minimum":0.0,"maximum":1.0}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://project/active` | Active Tunner Project | `application/json` | Serialized state of the currently loaded .tunner project package in session. |
| `tunner://projects/workspace` | Workspace Projects and Presets | `application/json` | Lists .tunner project packages and .tnt tool presets inside the authorized workspace directory. |
| `tunner://library/curated` | Curated Offline Song Library | `application/json` | Built-in curated song packages returned by SongDecomposerService.getCuratedLibrary(). |
| `tunner://library/templates` | Song Decomposition Templates | `application/json` | Ready-to-decompose melody templates from SongDecomposerService.getDecompositionTemplates(). |
| `tunner://minus-one/session` | Active Minus-One Session | `application/json` | State and pedagogical metrics of the active Minus-One practice ensemble session. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `create_practice_arrangement_package` | Creates a multi-stem practice arrangement from melody notation, adapts it to a target instrument, configures Minus-One, and saves a .tunner project. | <code>[{"name":"title","description":"Title of the arrangement.","required":true},{"name":"instrumentId","description":"Target instrument ID (e.g. \"flute\", \"violin\", \"cello\").","required":true},{"name":"melodyNotation","description":"Melody string (e.g. \"Do4:4 Re4:4 Mi4:4 Fa4:4\").","required":false},{"name":"projectPath","description":"Workspace-relative .tunner file path.","required":false}]</code> |
| `audit_tunner_project_file` | Loads an existing .tunner project file, inspects its rack modules, patchbay routing, tuning calibration, and embedded scores. | <code>[{"name":"relativePath","description":"Workspace-relative path to the .tunner project file.","required":true}]</code> |

## 5.21 Módulo `dsl_terminal`

Validación/ejecución del DSL Tunner y comandos del shell de estudio.

**Fuente:** [`lib/mcp/modules/dsl_terminal_mcp_module.dart`](../../lib/mcp/modules/dsl_terminal_mcp_module.dart)  
**Primitivas:** 6 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_dsl_validate` | Lexes and parses Tunner DSL source code without executing side effects, returning AST statement count and diagnostics. | <code>{"type":"object","required":["sourceCode"],"properties":{"sourceCode":{"type":"string"}}}</code> |
| `tunner_dsl_execute` | Parses and executes a Tunner DSL script against StudioOsAudioKernel with configurable dry-run mode and anti-DoS guardrails (maxStatements, maxLoopDepth). | <code>{"type":"object","required":["sourceCode"],"properties":{"sourceCode":{"type":"string"},"dryRun":{"type":"boolean","default":false},"initialBpm":{"type":"number","minimum":20.0,"maximum":300.0,"default":120.0},"maxStatements":{"type":"integer","minimum":1,"maximum":50000,"default":10000},"maxLoopDepth":{"type":"integer","minimum":1,"maximum":16,"default":8}}}</code> |
| `tunner_dsl_stop_scheduled` | Cancels all active scheduled DSL note/chord timers and dispatches a global stop transport event. | <code>{"type":"object","properties":{}}</code> |
| `tunner_dsl_pitch_math` | Computes MIDI note number, equal-temperament frequency in Hz, and optional rhythmic duration in milliseconds. | <code>{"type":"object","properties":{"pitch":{"type":"string"},"midiNote":{"type":"integer","minimum":0,"maximum":127},"referencePitchHz":{"type":"number","minimum":200.0,"maximum":1000.0,"default":440.0},"fraction":{"type":"string"},"bpm":{"type":"number","minimum":20.0,"maximum":300.0,"default":120.0}}}</code> |
| `tunner_os_execute` | Executes a command line through the TunnerOsKernel O(1) domain dispatcher. | <code>{"type":"object","required":["commandLine"],"properties":{"commandLine":{"type":"string"}}}</code> |
| `tunner_kernel_clear_history` | Clears the in-memory StudioOsAudioKernel acoustic event history. | <code>{"type":"object","properties":{}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://dsl/templates` | Tunner DSL Template Catalog | `application/json` | Canonical offline catalog of Tunner DSL scripts ready for validation or execution. |
| `tunner://dsl/grammar` | Tunner DSL Grammar Specification | `application/json` | Structured summary of Tunner DSL statements, targets, units, pitch notations, and execution guardrails. |
| `tunner://kernel/events` | Studio OS Audio Kernel Event History | `application/json` | Bounded chronological history of acoustic events dispatched through StudioOsAudioKernel. |
| `tunner://terminal/domains` | Tunner OS Terminal Domains | `application/json` | Registered command domains in TunnerOsKernel and connectivity status of attached domain ports. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `tunner_dsl_compose_and_verify` | Guides the agent to read the Tunner DSL grammar and templates, author a script, validate syntax, dry-run verify duration, and execute safely. | <code>[{"name":"musicalIdea","description":"Musical objective (e.g., modal ambient pad in D Dorian, 128 BPM bassline).","required":false}]</code> |
| `tunner_os_cli_workflow` | Guides the agent to inspect available Tunner OS terminal domains and chain verified CLI commands. | <code>[{"name":"objective","description":"Operational objective (e.g., audit DSP and set clock to 124 BPM).","required":false}]</code> |

## 5.22 Módulo `workspace_fs`

Listado y operaciones de archivos limitadas a la raíz del workspace.

**Fuente:** [`lib/mcp/modules/workspace_fs_mcp_module.dart`](../../lib/mcp/modules/workspace_fs_mcp_module.dart)  
**Primitivas:** 10 tools, 4 resources, 2 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_fs_list_workspace` | Lists the workspace file tree, optionally filtered case-insensitively by searchQuery. | <code>{"type":"object","properties":{"searchQuery":{"type":"string"}}}</code> |
| `tunner_fs_read_file` | Reads a file from the sandboxed workspace as UTF-8 text or Base64. | <code>{"type":"object","required":["relativePath"],"properties":{"relativePath":{"type":"string"},"asBase64":{"type":"boolean","default":false}}}</code> |
| `tunner_fs_write_file` | Creates or overwrites a file inside the sandboxed workspace using UTF-8 text or Base64 content. | <code>{"type":"object","required":["relativePath","content"],"properties":{"relativePath":{"type":"string"},"content":{"type":"string"},"isBase64":{"type":"boolean","default":false}}}</code> |
| `tunner_fs_manage_node` | Manages workspace folders and files: create_folder, rename, move, or delete. | <code>{"type":"object","required":["action","relativePath"],"properties":{"action":{"type":"string","enum":["create_folder","rename","move","delete"]},"relativePath":{"type":"string"},"targetPath":{"type":"string"},"newName":{"type":"string"}}}</code> |
| `tunner_package_decode` | Decodes a .tunner project container in a background Isolate with optional SHA-256 cryptographic integrity verification. | <code>{"type":"object","required":["relativePath"],"properties":{"relativePath":{"type":"string"},"verifyHashes":{"type":"boolean","default":true}}}</code> |
| `tunner_package_encode` | Encodes a canonical .tunner project container with SHA-256 signatures in a background Isolate and writes it into the workspace. | <code>{"type":"object","required":["outputRelativePath","manifest"],"properties":{"outputRelativePath":{"type":"string"},"manifest":{"type":"object"},"routingMatrixJson":{"type":"object"},"scoreJson":{"type":"object"},"synthPresetJson":{"type":"object"},"djSessionJson":{"type":"object"},"audioFilePaths":{"type":"array","items":{"type":"string"}}}}</code> |
| `tunner_ui_set_theme` | Selects an active studio theme skin by skinId and emits the ui.theme.changed IPC event. | <code>{"type":"object","required":["skinId"],"properties":{"skinId":{"type":"string"}}}</code> |
| `tunner_ui_import_theme` | Imports a custom .tntheme JSON definition, activates it, and emits ui.theme.imported / ui.theme.changed IPC events. | <code>{"type":"object","required":["themeJson"],"properties":{"themeJson":{"type":"string"}}}</code> |
| `tunner_ui_set_dock_layout` | Applies a docking layout preset, moves a panel to a target zone, and/or updates split ratios, emitting ui.docking.layout_changed. | <code>{"type":"object","properties":{"preset":{"type":"string","enum":["default","club_classic","hardware_focus","stems_studio","three_columns"]},"movePanel":{"type":"object","required":["panelId","targetZone"],"properties":{"panelId":{"type":"string"},"targetZone":{"type":"string","enum":["left","center","right","bottom","floating"]}}},"ratios":{"type":"object","properties":{"left":{"type":"number","minimum":0.15,"maximum":0.6},"right":{"type":"number","minimum":0.15,"maximum":0.6},"bottom":{"type":"number","minimum":0.15,"maximum":0.6}}}}}</code> |
| `tunner_ui_navigate_tab` | Switches the active Tunner Studio workspace tab and emits the ui.navigation.tab_changed IPC event. | <code>{"type":"object","required":["tabId"],"properties":{"tabId":{"type":"string","enum":["home","tuner","learning","studio","library","dj"]}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://workspace/tree` | Workspace File Tree | `application/json` | Complete hierarchical directory and file tree inside the sandboxed Tunner workspace. |
| `tunner://ui/themes` | Studio Theme Skins Catalog | `application/json` | Catalog of available .tntheme studio skins and currently active skin identifier. |
| `tunner://ui/docking/layout` | Studio Docking Layout | `application/json` | Current multi-panel DAW docking zone assignment, split ratios, and available presets. |
| `tunner://ui/navigation/tabs` | Studio Navigation Tabs | `application/json` | Canonical Tunner Studio workspace tabs and active tab identifier. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `tunner_project_archive_audit` | Guides the agent to scan the workspace tree for .tunner project archives, verify SHA-256 integrity, and summarize manifest contents. | <code>[{"name":"packagePath","description":"Optional relative path of a specific .tunner archive to audit.","required":false}]</code> |
| `tunner_workspace_layout_personalizer` | Guides the agent to inspect themes, docking layout, and navigation tabs to configure the workspace for a requested musical workflow. | <code>[{"name":"taskType","description":"Musical task (e.g., vocal_rehearsal, dj_mix, dsl_composition, mastering).","required":false}]</code> |

## 5.23 Módulo `persistence_shell`

Preferencias de usuario, temas, layout del dock, navegación y workspace activo.

**Fuente:** [`lib/mcp/modules/persistence_shell_mcp_module.dart`](../../lib/mcp/modules/persistence_shell_mcp_module.dart)  
**Primitivas:** 7 tools, 6 resources, 3 prompts.

### Tools

| Nombre | Descripción | Input schema JSON |
|---|---|---|
| `tunner_get_user_settings` | Reads the persisted AppUserSettingsEntity snapshot atomically, optionally filtered by logical sections (audio, workspace, pedagogy, themes, history). | <code>{"type":"object","properties":{"sections":{"type":"array","items":{"type":"string","enum":["audio","workspace","pedagogy","themes","history"]},"description":"Optional list of sections to return. Omit to return the complete settings map."}}}</code> |
| `tunner_update_user_settings` | Atomically updates one or more user preferences (referencePitch, bpm, selectedInstrumentId, selectedTemperamentId, temperamentRootKey, isSmartWaitEnabled, displayMode, dspEngineName, targetRenderFps, centsPrecision, themes, activeScoreId) and notifies the live GUI via IPC if connected. | <code>{"type":"object","properties":{"referencePitch":{"type":"number","minimum":415.0,"maximum":466.0},"bpm":{"type":"integer","minimum":20,"maximum":300},"selectedInstrumentId":{"type":"string"},"selectedTemperamentId":{"type":"string"},"temperamentRootKey":{"type":"integer","minimum":0,"maximum":11},"isSmartWaitEnabled":{"type":"boolean"},"displayMode":{"type":"string","enum":["essential","conservatoryPro"]},"dspEngineName":{"type":"string"},"targetRenderFps":{"type":"integer","minimum":30,"maximum":144},"centsPrecision":{"type":"number","minimum":0.1,"maximum":1.0},"selectedThemeId":{"type":"string"},"activeStudioThemeId":{"type":"string"},"activeScoreId":{"type":"string"}}}</code> |
| `tunner_reset_user_settings` | Resets persisted user settings back to AppUserSettingsEntity.defaultSettings by clearing the atomic JSON settings file (requires confirm=true). | <code>{"type":"object","required":["confirm"],"properties":{"confirm":{"type":"boolean","description":"Must be explicitly true to confirm resetting all user settings."}}}</code> |
| `tunner_switch_workspace` | Switches the active studio workspace (learning, composition, production), applies optional tool visibility overrides, persists atomically, and emits a workspace.switched IPC event. | <code>{"type":"object","required":["workspace"],"properties":{"workspace":{"type":"string","enum":["learning","composition","production"]},"configurationOverrides":{"type":"object","properties":{"showMetronome":{"type":"boolean"},"showStrobeTuner":{"type":"boolean"},"showSheetMusicCanvas":{"type":"boolean"},"showAcousticSpectrogram":{"type":"boolean"},"showChordAnalyzer":{"type":"boolean"}}}}}</code> |
| `tunner_search_tools` | Searches the global Tunner tool catalog (AppToolCatalog) using diacritic-insensitive free-text search and optional category filtering. | <code>{"type":"object","properties":{"query":{"type":"string","default":"","description":"Free-text search query."},"category":{"type":"string","description":"Optional AppToolCategory name (tuner, metronome, learning, recording, library, acousticLab, settings)."}}}</code> |
| `tunner_manage_custom_theme` | Lists, creates/updates (upsert), deletes, or selects custom Pure Dart ThemePaletteData entries persisted in AppUserSettingsEntity. | <code>{"type":"object","required":["action"],"properties":{"action":{"type":"string","enum":["list","upsert","delete","select"]},"themeId":{"type":"string"},"studioThemeId":{"type":"string"},"paletteData":{"type":"object","description":"ThemePaletteData JSON object required when action=\"upsert\"."}}}</code> |
| `tunner_seed_workspace_assets` | Generates canonical seed WAV audio files via StudioWorkspaceSeedProvider and writes them into a sandboxed directory inside the workspace. | <code>{"type":"object","properties":{"targetDirectory":{"type":"string","default":".","description":"Relative or workspace-contained target directory for seed files."},"overwrite":{"type":"boolean","default":false,"description":"When true, overwrites existing seed files."}}}</code> |

### Resources

| URI | Nombre | MIME | Descripción |
|---|---|---|---|
| `tunner://settings/current` | Current User Settings | `application/json` | Persisted global user settings snapshot (AppUserSettingsEntity) loaded atomically from disk. |
| `tunner://workspace/active` | Active Studio Workspace | `application/json` | Active WorkspaceType (learning, composition, production), tool visibility configuration, and score summary. |
| `tunner://catalog/tools` | Global Tunner Tool Catalog | `application/json` | Complete navigable catalog of Tunner tools (AppToolCatalog) organized across functional categories. |
| `tunner://help/tools` | Pedagogical and Acoustic Reference Guide | `application/json` | Pure Dart technical and pedagogical reference guide with acoustic formulas and standard workflow shortcuts. |
| `tunner://themes/palettes` | Custom Theme Palettes and Active Skin | `application/json` | Active theme identifiers and custom Pure Dart ARGB32 palettes persisted in AppUserSettingsEntity. |
| `tunner://runtime/capabilities` | Headless Runtime Capabilities and Diagnostics | `application/json` | Diagnostics for HeadlessCompositionRoot: native DSP FFI status, persistence path, IPC GUI attachment, and mounted services. |

### Prompts

| Nombre | Descripción | Argumentos JSON |
|---|---|---|
| `tunner_configure_studio_session` | Configures the studio environment (concert pitch A4, temperament, instrument, workspace, and tool panels) for a specific musical goal. | <code>[{"name":"goal","description":"Session goal (e.g. baroque rehearsal at 415 Hz, beginner vocal practice, acoustic lab).","required":false},{"name":"workspace","description":"Target workspace (learning, composition, production).","required":false},{"name":"referencePitchA4","description":"Target concert pitch A4 in Hz (e.g. 415.0, 440.0, 442.0).","required":false}]</code> |
| `tunner_discover_workflow_tools` | Maps a complex musical task to the exact sequence of Tunner modules, tools, and acoustic formulas required. | <code>[{"name":"taskDescription","description":"Description of the musical or audio engineering task.","required":false}]</code> |
| `tunner_backup_and_migrate_settings` | Audits, backs up, updates, or safely resets user settings, presets, and custom theme palettes. | <code>[{"name":"operation","description":"Desired operation (audit, backup, migrate, reset).","required":false}]</code> |

## 6. Rendimiento y Operación

El servidor headless evita crear la UI Flutter y usa recursos locales. Tools que procesan WAV, renderizan partituras o recorren archivos pueden tardar según tamaño de entrada; el cliente debe respetar cancelación MCP cuando esté disponible y no asumir una latencia realtime de audio para operaciones batch. No se agregan servicios HTTP ni dependencias remotas.

## 7. Validación y Actualización del Catálogo

- El inventario del snapshot se contrastó instanciando cada feature module, registrándolo en un `McpRegistry` aislado y sumando descriptores; el servidor headless informó 23 módulos, 192 tools, 78 resources y 44 prompts.
- El smoke/regression de referencia es `test/mcp/e2e/tunner_mcp_server_e2e_test.dart`; hay cobertura adicional del proceso AOT en `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart`.
- Al cambiar módulos, schemas o primitivas, actualiza este inventario desde el registro actual y corre los tests MCP. No edites los conteos manualmente sin ejecutar la comprobación.
- El snapshot original contenía comentarios que decían 17 módulos pese a `expectedModuleCount = 23`; este cambio los alinea con los 23 módulos registrados y también corrige el nombre de la prueba E2E.

## 8. Referencias Técnicas

1. [Especificación oficial MCP 2026-07-28](https://blog.modelcontextprotocol.io/posts/2026-07-28/).
2. `packages/tunner_mcp/lib/src/protocol/mcp_dispatcher.dart` — lifecycle y métodos.
3. `packages/tunner_mcp/lib/src/protocol/mcp_registry.dart` — registro, duplicate guards y validación de schemas.
4. `lib/mcp/tunner_mcp_bootstrap.dart` — módulos y perfiles.
5. `lib/mcp/security/workspace_path_guard.dart` — límites del workspace.
