# Documentacion Tecnica: MCP Headless Veraz sin Datos Fabricados ni Falsos Exitos (A2-US-2.5 / Issue #329)

- **ID del Documento:** `DOC-MCP-2026-0329`
- **Titulo Oficial:** Endurecimiento de Veracidad Headless y Validacion Estricta de Entradas en Tunner MCP (`MCP-15`, `MCP-18`, `MCP-27`)
- **Estado:** Approved
- **Fecha de Creacion:** 2026-12-01
- **Ultima Modificacion:** 2026-12-01
- **Fase Asociada:** Fase 2 / Auditoria Integral v2
- **Autor / Revisor Principal:** Equipo de Ingenieria Tunner

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion tecnica formaliza las correcciones de veracidad y validacion de entradas para el servidor Model Context Protocol (MCP) de Tunner (`A2-US-2.5`, Issue `#329`), resolviendo los hallazgos `MCP-15`, `MCP-18` y `MCP-27` de la auditoria forense integral v2. El objetivo es garantizar que ninguna herramienta MCP en modo headless fabrique resultados sinteticos, reporte rutas de archivos inexistentes, acepte contenedores WAV truncados como transcripciones exitosas o aplique valores de respaldo silenciosos ante entradas acusticas, musicales o ritmicas invalidas.

El impacto directo es eliminar falsos exitos y datos inventados en las respuestas JSON-RPC y `McpToolResult` consumidas por agentes externos e integraciones headless, manteniendo intactos los limites de Clean Architecture (`domain/` en Dart puro, `ARCH-07`).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Durante la auditoria v2 se identificaron cinco comportamientos no veraces en el modo headless del servidor MCP:

1. **Dispositivos de audio inexistentes (`MCP-15`):** `StudioAudioDeviceMatrixService.selectInputDevice` y `selectOutputDevice` (y `MemoryStudioAudioInputEngine.setInputDevice`) fabricaban entidades `AudioDeviceEntity` sinteticas mediante `orElse` cuando el `deviceId` no existia, haciendo que `tunner_audio_select_device` reportara exito sobre hardware inexistente.
2. **Captura maestra ficticia en headless (`MCP-15`):** `tunner_audio_master_capture` delegaba en `MemoryStudioMasterCaptureService` sin verificar que no existe flujo de audio fisico ni archivo escrito en disco, reportando una ruta de archivo inexistente como captura exitosa.
3. **Informe pedagogico con muestra fabricada (`MCP-15`):** `PedagogyEvalMcpModule._handleExportPedagogicalReportPdf` recurria a `PedagogicalSessionData.sample()` cuando no habia sesion ni evaluacion real previa, exportando un PDF con metricas sinteticas (88.5%).
4. **Analisis DJ de silencio con BPM/tonalidad inventados (`MCP-15`):** `DjMixerMcpModule` (`tunner_dj_analyze_track`), apoyado en `BpmBeatTrackerEngine` y `DjHarmonicCamelotEngine`, reportaba `120.0 bpm` y `1A` (`Abm`) al analizar buffers de silencio, debido al fallback de `120.0` y a la seleccion del primer candidato de la rueda Camelot ante correlacion nula.
5. **Transcripcion WAV tolerante a archivos truncados o vacios (`MCP-18`):** `ImportersOmrMcpModule._handleTranscribeWav` delegaba en `AudioToScoreTranscriptionEngine._decodeAudioToMonoFloats`, que interpretaba bytes truncados o sin cabecera valida como PCM crudo y devolvia `hasResult: true` con `totalNotes: 0`.
6. **Validacion laxa de frecuencias, temperamentos y fracciones (`MCP-27`):** `TunerAcousticMcpModule` aceptaba frecuencias no acotadas como `1e308` Hz (derivando notas absurdas como `C#1019`) y temperamentos inexistentes via `TemperamentEngine.getById` (cayendo a `equal`); `DslTerminalMcpModule` y `TunnerDslInterpreter.parseFraction` aceptaban fracciones invalidas como `1/0`, cayendo silenciosamente a `0.25` (500 ms a 120 BPM).

### 2.2 Fundamento Teorico / Fisico / Musical
- **Rango acustico musical canonico:** Conforme a la constitucion del proyecto (`AGENTS.md`), el rango instrumental y orquestal cubre desde $A_0 = 27.5\text{ Hz}$ (MIDI 21) hasta $C_8 \approx 4186.01\text{ Hz}$ (MIDI 108):
  $$f(\text{MIDI}) = f_{A4} \cdot 2^{\frac{\text{MIDI} - 69}{12}}$$
  Para $f_{A4} = 440.0\text{ Hz}$, $f(21) = 27.5\text{ Hz}$ y $f(108) \approx 4186.00904\text{ Hz} \le 4186.01\text{ Hz}$.
- **Contenedor RIFF/WAVE:** Un archivo WAV PCM estandar exige cabecera `RIFF` (4 bytes), `riffSize` coherente con la longitud real ($8 + \text{riffSize} \le \text{bytes.length}$), firma `WAVE`, chunk `fmt ` ($\ge 16$ bytes) con formato, canales ($>0$) y tasa de muestreo ($>0$) validos, y chunk `data` con tamaño declarado estrictamente contenido dentro del buffer real y $>0$ bytes.
- **Umbral de silencio RMS:** Un nivel RMS inferior a $10^{-4}$ lineal ($-80\text{ dBFS}$) carece de contenido armonico o transitorio discernible frente al suelo de cuantizacion de 16 bits.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (`MCP-15`):** `StudioAudioDeviceMatrixService.selectInputDevice` y `selectOutputDevice` deben esperar la inicializacion de endpoints y lanzar `ArgumentError` si `deviceId` no pertenece a `availableInputs`/`availableOutputs`. `tunner_audio_select_device` debe capturar el fallo y devolver `McpToolResult.error` (`isError: true`).
- **REQ-02 (`MCP-15`):** `tunner_audio_master_capture` debe validar `action` y el confinamiento de ruta (`WorkspacePathGuard`) y, cuando el backend de captura sea `MemoryStudioMasterCaptureService` (modo headless sin flujo de hardware real a disco), devolver `McpToolResult.error` (`isError: true`) indicando indisponibilidad en headless en lugar de reportar una ruta ficticia.
- **REQ-03 (`MCP-15`):** `PedagogyEvalMcpModule._handleExportPedagogicalReportPdf` debe eliminar `PedagogicalSessionData.sample()` y devolver `McpToolResult.error` (`isError: true`) cuando no se provea `session` ni exista `_latestPracticeReport`.
- **REQ-04 (`MCP-15`):** `tunner_dj_analyze_track` (via `DjConsoleHeadlessController.analyzeWavBytes`) ante silencio o senal sin contenido tonal/ritmico determinable debe devolver `indeterminate: true` con `bpm: null`, `camelotKey: null` y `musicalKey: null`, sin fabricar `120` BPM ni `Abm`.
- **REQ-05 (`MCP-18`):** `tunner_transcribe_wav` debe validar estrictamente la cabecera `RIFF`/`WAVE`, el chunk `fmt `, el chunk `data` y que el tamaño real del buffer satisfaga los tamaños declarados; un WAV truncado, corrupto o con 0 notas transcritas debe devolver `McpToolResult.error` (`isError: true`), nunca `hasResult: true` con 0 notas.
- **REQ-06 (`MCP-27`):** `TunerAcousticMcpModule` debe validar que toda frecuencia de entrada sea finita y pertenezca a `[27.5, 4186.01]` Hz (rechazando `1e308` Hz, `NaN`, `Infinity` y valores fuera de rango) y que todo `temperamentId` exista en `TemperamentEngine.allTemperaments` (rechazando IDs inexistentes mediante `McpException.invalidParams`).
- **REQ-07 (`MCP-27`):** `DslTerminalMcpModule` (`tunner_dsl_pitch_math`, `tunner_dsl_validate`, `tunner_dsl_execute`), `TunnerDslParser` y `TunnerDslInterpreter` deben rechazar fracciones ritmicas invalidas (como `1/0`, `0/4`, valores negativos o texto no numerico) y valores no finitos en lugar de recurrir silenciosamente a `0.25` (500 ms).

### 3.2 Casos de Borde y Condiciones de Error
- Dispositivo inexistente en `tunner_audio_select_device` (ej. `nonexistent_device`) -> `isError: true`.
- Path traversal en `tunner_audio_master_capture` -> sigue lanzando `McpErrorCodes.securityViolation` (`-32002`) antes de reportar indisponibilidad headless.
- Ruta valida en `tunner_audio_master_capture` en headless -> `isError: true` sin crear ni reportar archivo ficticio.
- WAV con cabecera `RIFF`/`fmt `/`data` que declara 44100 bytes pero mide 128 bytes -> `isError: true` en `tunner_transcribe_wav`.
- WAV valido de silencio puro -> `indeterminate: true` en `tunner_dj_analyze_track` y `isError: true` en `tunner_transcribe_wav`.
- `frequencyHz: 1e308` o `temperamentId: 'nonexistent'` en `tunner_frequency_to_note` / `tunner_temperament_table` -> error JSON-RPC `-32602` (`invalidParams`).
- `fraction: '1/0'` en `tunner_dsl_pitch_math` o `note C4 1/0;` en `tunner_dsl_validate` / `tunner_dsl_execute` -> rechazado explicitamente sin fallback a 500 ms.

---

## 4. Diseño Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)
- `OfflineWavDecoder` (`lib/core/audio/domain/offline_wav_decoder.dart`): incorpora `validateStrict(Uint8List wavBytes)` verificando longitudes declaradas en `RIFF`, `fmt ` y `data` contra la longitud real del buffer.
- `BpmBeatTrackerEngine` y `DjHarmonicCamelotEngine` (`lib/features/dj_console/domain/`): exponen `estimateBpmOrNull` y `estimateCamelotKeyOrNull` devolviendo `null` cuando no hay energia ni correlacion suficiente, preservando los metodos heredados para compatibilidad interna.
- `DjConsoleHeadlessController` (`lib/features/dj_console/domain/`): `DjTrackAnalysisResult` incorpora estado `indeterminate`, `detectedBpm` y `detectedCamelotKey` nulables para serializacion veraz.
- `TemperamentEngine` (`lib/features/tuner/domain/temperament_engine.dart`): expone `tryGetById(String id)` que devuelve `null` si el ID no existe.
- `TunnerDslInterpreter` y `TunnerDslParser` (`lib/core/dsl/domain/`): incorporan `tryParseFraction`, `tryCalculateDurationMs`, `tryPitchToMidi` y validacion sintactica de fracciones con denominador positivo y no nulo.

### 4.2 Capa de Infraestructura / Datos y Modulos MCP
- `StudioAudioDeviceMatrixService` y `MemoryStudioAudioInputEngine` (`lib/core/audio/infrastructure/`): eliminan el `orElse` que fabricaba dispositivos inexistentes y aseguran la espera de inicializacion de endpoints antes de resolver IDs.
- Modulos MCP (`core_audio_mcp_module.dart`, `pedagogy_eval_mcp_module.dart`, `dj_mixer_mcp_module.dart`, `importers_omr_mcp_module.dart`, `tuner_acoustic_mcp_module.dart`, `dsl_terminal_mcp_module.dart`): implementan las guardas y respuestas veraces sin alterar las fronteras de `domain/` ni introducir ciclos en `lib/`.

### 4.3 Capa de Presentacion (Presentation Layer)
No se requieren cambios en widgets ni ViewModels de UI.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia y complejidad:** La validacion de cabeceras RIFF recorre unicamente los descriptores de chunk ($O(C)$ con $C$ pequeno, $\ll 1\text{ ms}$). La deteccion de silencio RMS es $O(N)$ lineal en una sola pasada sin asignaciones adicionales en memoria.
- **Sin busy-waiting ni dependencias de red:** Todo el procesamiento permanece local y determinista.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Suite de regresion dedicada en `test/mcp/a2_us_2_5_truthful_headless_mcp_test.dart` reproduciendo los hallazgos `MCP-15`, `MCP-18` y `MCP-27`.
- [x] Ejecucion completa de `test/mcp/` y `test/core/architecture/` (incluyendo `ARCH-07`).
- [x] Verificacion de `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-pub`.

---

## 7. Referencias Tecnicas y Bibliografia

1. `docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md` (Hallazgos `MCP-15`, `MCP-18`, `MCP-27`).
2. `AGENTS.md` (Constitucion de Arquitectura y Estabilidad Acustica de Tunner).
3. Especificacion RIFF/WAVE PCM de Microsoft / Multimedia Programming Interface.
