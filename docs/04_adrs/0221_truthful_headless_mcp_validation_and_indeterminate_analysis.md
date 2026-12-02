# ADR 0221: Validacion Estricta y Respuestas Indeterminadas Veraces en Tunner MCP Headless

- **Estado:** Accepted
- **Fecha:** 2026-12-01
- **Contexto:** Auditoria v2 (`A2-US-2.5` / Issue `#329`, hallazgos `MCP-15`, `MCP-18`, `MCP-27`).

## Contexto

Varias herramientas del servidor MCP headless y servicios subyacentes enmascaraban fallos reales, ausencia de hardware o entradas invalidas mediante valores de respaldo sinteticos: creacion dinamica de dispositivos inexistentes, rutas de grabacion maestras inexistentes en disco, reportes PDF con `PedagogicalSessionData.sample()`, estimacion de `120 bpm` / `Abm` sobre silencio en el analizador DJ, exito aparente con 0 notas sobre archivos WAV truncados, aceptacion de frecuencias fuera de rango (`1e308` Hz) o temperamentos inexistentes, y evaluacion de `1/0` como 500 ms en el interprete DSL.

## Decision

1. **Separar metodos estrictos/nulables para contratos veraces sin romper compatibilidad interna:**
   - Se introducen `OfflineWavDecoder.validateStrict`, `BpmBeatTrackerEngine.estimateBpmOrNull`, `DjHarmonicCamelotEngine.estimateCamelotKeyOrNull`, `TemperamentEngine.tryGetById`, `TunnerDslInterpreter.tryParseFraction` / `tryCalculateDurationMs` / `tryPitchToMidi` y el campo `indeterminate` en `DjTrackAnalysisResult`.
2. **Rechazo explicito en las fronteras de infraestructura y modulos MCP:**
   - `StudioAudioDeviceMatrixService` espera la inicializacion de endpoints y rechaza IDs ausentes con `ArgumentError`; `CoreAudioMcpModule` traduce el rechazo a `McpToolResult.error` (`isError: true`) y reporta `isError: true` para `tunner_audio_master_capture` cuando no hay backend fisico de captura en disco en modo headless.
   - `PedagogyEvalMcpModule` elimina el fallback `PedagogicalSessionData.sample()` y exige sesion o evaluacion real (`isError: true`).
   - `DjMixerMcpModule` emite `indeterminate: true` con `bpm: null`, `camelotKey: null` y `musicalKey: null` ante silencio o ausencia de señal determinable.
   - `ImportersOmrMcpModule` valida el contenedor RIFF/WAVE completo y exige al menos una nota transcrita en `tunner_transcribe_wav`, retornando `isError: true` ante truncamientos o ceros.
   - `TunerAcousticMcpModule` y `DslTerminalMcpModule` validan frecuencias finitas dentro del rango `[27.5, 4186.01]` Hz, temperamentos existentes y fracciones ritmicas validas con denominador positivo no nulo.

## Consecuencias

- **Positivas:** Los clientes MCP reciben errores claros o estado indeterminado explicito en lugar de datos inventados; la capa `domain/` permanece en Dart puro sin ciclos nuevos (`ARCH-07`).
- **Negativas / Trade-offs:** Las pruebas heredadas que invocaban `selectInputDevice('mic_usb')` con un ID inexistente deben usar un ID real registrado por el motor de entrada (`mock_scarlett_usb`) y probar por separado el rechazo de IDs desconocidos.
