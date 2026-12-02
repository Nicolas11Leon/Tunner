# Plan de Implementacion: MCP Headless Veraz sin Datos Fabricados ni Falsos Exitos (A2-US-2.5 / Issue #329)

- **ID del Plan:** `PLAN-A2-MCP-2026-0329`
- **Titulo de la Implementacion:** Correccion de Hallazgos MCP-15, MCP-18 y MCP-27 para Veracidad Headless en Tunner MCP
- **Fase del Proyecto:** Fase 2 (Auditoria Integral v2)
- **Estado:** En Progreso
- **ADR Relacionado:** [0221_truthful_headless_mcp_validation_and_indeterminate_analysis.md](../04_adrs/0221_truthful_headless_mcp_validation_and_indeterminate_analysis.md)
- **Documento Funcional Base:** [doc_a2_us_2_5_truthful_headless_mcp.md](../03_technical_specifications/doc_a2_us_2_5_truthful_headless_mcp.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Eliminar las fabricaciones silenciosas de datos y falsos exitos en los modulos MCP headless de Tunner (`core_audio`, `pedagogy_eval`, `dj_mixer`, `importers_omr`, `tuner_acoustic` y `dsl_terminal`) junto con sus servicios subyacentes de dominio e infraestructura, asegurando que errores, indisponibilidades headless, entradas fuera de rango y audios indeterminados se reporten de forma veraz y verificable.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/core/audio/infrastructure/studio_audio_device_matrix_service.dart` y `memory_studio_audio_input_engine.dart`
  - `lib/core/audio/domain/offline_wav_decoder.dart`
  - `lib/features/dj_console/domain/bpm_beat_tracker_engine.dart`, `dj_harmonic_camelot_engine.dart`, `dj_console_headless_controller.dart`
  - `lib/features/tuner/domain/temperament_engine.dart`
  - `lib/core/dsl/domain/tunner_dsl_interpreter.dart` y `tunner_dsl_parser.dart`
  - `lib/mcp/modules/core_audio_mcp_module.dart`, `pedagogy_eval_mcp_module.dart`, `dj_mixer_mcp_module.dart`, `importers_omr_mcp_module.dart`, `tuner_acoustic_mcp_module.dart`, `dsl_terminal_mcp_module.dart`
  - Pruebas de regresion en `test/mcp/a2_us_2_5_truthful_headless_mcp_test.dart` y ajuste en pruebas afectadas por el rechazo estricto de dispositivos inexistentes.
- **Excluido (Out-of-Scope):**
  - Cambios de protocolo MCP generales (`MCP-08` a `MCP-14`, `MCP-20` a `MCP-24`) o compilacion de binarios AOT en `build/`.
  - Modificaciones en la interfaz grafica Flutter (`presentation/`).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK y Flutter SDK locales (`/home/nicomania11/desarrollo/flutter/bin/flutter`, `/home/nicomania11/desarrollo/flutter/bin/dart`).
  - Cero paquetes externos adicionales; toda la logica reside en Dart puro.
- **Riesgo Tecnologico:**
  - Introduce dependencias nativas o FFI: No.
  - Afecta el rendimiento del bucle principal de Flutter: No; las validaciones son O(1) o lineales en invocaciones headless puntuales.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Validadores y Estimadores Nulables Puros)
- [x] `OfflineWavDecoder`: agregar `validateStrict` para verificar cabecera `RIFF`/`WAVE`, chunk `fmt `, chunk `data` no vacio y coincidencia de longitud declarada vs bytes reales.
- [x] `BpmBeatTrackerEngine` y `DjHarmonicCamelotEngine`: agregar variantes `OrNull` que retornen `null` ante silencio, duracion insuficiente o correlacion tonal nula, sin alterar `estimateBpm` / `estimateCamelotKeyFromSamples`.
- [x] `DjConsoleHeadlessController` / `DjTrackAnalysisResult`: reflejar `indeterminate`, `detectedBpm` y `detectedCamelotKey` en `analyzeWavBytes` y `toJson`.
- [x] `TemperamentEngine`: agregar `tryGetById` sin fallback silencioso.
- [x] `TunnerDslInterpreter` y `TunnerDslParser`: agregar `tryParseFraction`, `tryCalculateDurationMs`, `tryPitchToMidi` y rechazo sintactico de fracciones invalidas como `1/0`.

### Paso 2: Capa de Infraestructura y Modulos MCP
- [x] `StudioAudioDeviceMatrixService` y `MemoryStudioAudioInputEngine`: esperar inicializacion de endpoints y lanzar `ArgumentError` si el dispositivo no existe.
- [x] `CoreAudioMcpModule`: devolver `isError: true` en `tunner_audio_select_device` ante dispositivos inexistentes y en `tunner_audio_master_capture` cuando no exista backend fisico de captura en headless (preservando `securityViolation` por traversal).
- [x] `PedagogyEvalMcpModule`: eliminar `PedagogicalSessionData.sample()` y devolver `isError: true` cuando no haya sesion ni reporte real.
- [x] `DjMixerMcpModule`: devolver resultado con `indeterminate: true` y sin BPM ni tonalidad inventados ante silencio en `tunner_dj_analyze_track`.
- [x] `ImportersOmrMcpModule`: validar WAV estrictamente en `tunner_transcribe_wav` (y carga `.wav` en `tunner_import_score`), devolviendo `isError: true` para WAV truncados o con 0 notas transcritas.
- [x] `TunerAcousticMcpModule` y `DslTerminalMcpModule`: validar frecuencias finitas en `[27.5, 4186.01]` Hz, temperamentos existentes y fracciones validas sin fallback silencioso.

### Paso 3: Capa de Presentacion (ViewModels y UI Canvas)
- No aplica; sin cambios en UI.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Crear `test/mcp/a2_us_2_5_truthful_headless_mcp_test.dart` cubriendo `MCP-15`, `MCP-18` y `MCP-27`.
- [x] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [x] Ejecutar `flutter analyze --no-pub`.
- [x] Ejecutar `flutter test --no-pub test/mcp/ test/core/architecture/` y pruebas relacionadas de `test/core/audio/` y `test/core/dsl/` y `test/features/dj_console/`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `a5d5ca8` en `origin/qa`.
- **Mitigacion Inmediata:** Reversion atomica de los commits de la rama `audit2/p2/us-2-5-mcp-headless-veraz-sin-datos-fabricados` sin impacto en persistencia ni migraciones de esquema.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a [AGENTS.md](../../AGENTS.md) y `ARCH-07` (`domain/` en Dart puro, cero ciclos nuevos).
- [x] Cero datos fabricados o falsos exitos en los casos listados (`MCP-15`, `MCP-18`, `MCP-27`).
- [x] Pruebas de regresion y arquitectura pasando al 100%.
- [x] Documentacion tecnica, plan y ADR redactados sin emojis.
