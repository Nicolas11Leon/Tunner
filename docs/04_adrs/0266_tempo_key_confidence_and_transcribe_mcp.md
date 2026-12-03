# ADR-0266: Estimación de Tempo (IOI), Tonalidad (Krumhansl-Schmuckler), Confianza por Nota y Tool MCP `tunner_transcribe_audio`

- **Estado:** Accepted
- **Fecha:** 2026-12-03
- **Historia:** A2-US-7.4 (#371)

---

## Contexto

El flujo de transcripción de audio a partitura (`UnifiedTranscriptionPipeline`) requería que el usuario o agente conociera el BPM de antemano, no estimaba la tonalidad resultante, no cuantificaba la certeza de cada nota ni diferenciaba perfiles de entrada (voz cantada, tarareo, silbido, instrumento). Además, el perfil MCP `--toolset=composition` no exponía una herramienta ergonómica unificada para transcribir audio directamente hacia `ScoreSession`.

## Decisión

1. **Perfiles acústicos declarativos (`TranscriptionSourceMode` / `TranscriptionSourceProfile`):**
   Se parametriza el rango de frecuencias (`minFreqHz`, `maxFreqHz`), `minClarity`, `silenceRms`, `minNoteDurationMs` y `confidenceThreshold` en una tabla inmutable por modo (`voice`, `hum`, `whistle`, `instrument`), evitando bifurcaciones dispersas en el pipeline.
2. **Estimación automática de tempo por IOI opcional (`int? bpm`):**
   Se cambia el parámetro `bpm` a opcional (`int? bpm`). Cuando es `null`, se estima el pulso mediante histograma ponderado con plegado de octavas sobre los intervalos inter-onset de `OnsetDetectionResult` y segmentos con tono; cuando se pasa un valor explícito, se preserva exactamente el comportamiento previo.
3. **Estimación de tonalidad Krumhansl-Schmuckler en Pure Dart:**
   Se correlaciona el histograma de clases de altura ponderado por duración contra los 24 perfiles mayor/menor de Krumhansl-Kessler, retornando cadenas compatibles con `Key.parse` (p. ej. `'C major'`, `'A minor'`).
4. **Confianza por nota y `uncertainSpans`:**
   Se propaga `clarity` desde `McleodPitchMethod` hacia `UnifiedPitchFrame` y se calcula `confidence` combinando claridad/energía, estabilidad en cents y duración, exponiendo `uncertainSpans` para confirmación interactiva del agente.
5. **Exposición MCP dual (`all` y `--toolset=composition`):**
   `ImportersOmrMcpModule` implementa `registerCompositionToolset(registry)` exponiendo únicamente `tunner_transcribe_audio`, y `TunnerMcpBootstrap` la incluye en `--toolset=composition` (manteniendo el total en 19 tools, dentro del límite de 20).

## Consecuencias

- **Positivas:** Cero dependencias externas, 100% offline/Pure Dart, retrocompatibilidad total con llamadores existentes que pasan `bpm`, y disponibilidad inmediata de transcripción guiada por confianza para agentes MCP.
- **Negativas / Trade-offs:** La estimación de tempo por IOI en melodías con notas muy largas o sin pulso claro puede requerir confirmación del usuario o ajuste manual vía `bpm`.
