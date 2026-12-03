# Especificación Técnica: Estimación de Tempo, Tonalidad, Confianza por Nota y Tool MCP `tunner_transcribe_audio`

## Metadatos del Documento

- **ID del Documento:** `DOC-TRANSCRIPTION-2026-A2-US-7-4`
- **Título Oficial:** `Estimación automática de tempo (IOI), tonalidad (Krumhansl-Schmuckler), confianza por nota y herramienta MCP tunner_transcribe_audio`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Fase 7 (Audit 2 - A2-US-7.4)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo

Esta especificación define la extensión del `UnifiedTranscriptionPipeline` para inferir automáticamente el tempo (`estimatedBpm`), la tonalidad (`estimatedKey`) y la confianza individual por nota (`confidence` en `[0.0, 1.0]`) junto con los tramos dudosos (`uncertainSpans`), soportando perfiles acústicos diferenciados (`voice`, `hum`, `whistle`, `instrument`). Asimismo, expone estas capacidades a agentes externos mediante la herramienta MCP `tunner_transcribe_audio`, disponible tanto en el perfil por defecto (`all`) como en `--toolset=composition`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Hasta A2-US-7.2, `UnifiedTranscriptionPipeline` asumía un tempo fijo (`bpm = 120`) cuando el usuario no conocía el pulso de su grabación, no reportaba la tonalidad inferida y carecía de métricas de incertidumbre por nota para guiar la revisión asistida por IA. Adicionalmente, un único conjunto de umbrales resultaba subóptimo al comparar fuentes tan distintas como un tarareo suave (`hum`), un silbido agudo (`whistle`) o un instrumento de rango extendido (`instrument`).

### 2.2 Fundamento Teórico / Matemático

1. **Estimación de Tempo por Intervalos Inter-Onset (IOI):**
   Dado un conjunto ordenado de marcas temporales de ataque $\{t_0, t_1, \dots, t_{n-1}\}$ (ms), se calculan los intervalos $\Delta t_i = t_{i+1} - t_i$ filtrados en el rango musical válido $[120\text{ ms}, 2500\text{ ms}]$. Cada intervalo genera candidatos de pulso en BPM:
   $$\text{BPM}(\Delta t) = \frac{60000}{\Delta t}$$
   Los candidatos fuera de $[60, 180]$ BPM se pliegan por octava ($\times 2$ o $/ 2$) y se acumulan en un histograma suavizado para seleccionar el pulso modal ponderado.

2. **Estimación de Tonalidad (Krumhansl-Schmuckler):**
   Se construye el vector cromático $X \in \mathbb{R}^{12}$ ponderado por la duración de cada segmento con tono:
   $$X[c] = \sum_{s \in \text{pitched},\; \text{midi}(s) \bmod 12 = c} \text{durationMs}(s)$$
   Se calcula la correlación de Pearson $r(X, P_{k,m})$ frente a las 24 rotaciones de los perfiles mayor y menor de Krumhansl-Kessler, eligiendo el par $(k, m)$ que maximiza $r$.

3. **Confianza por Nota:**
   Para cada segmento con tono se combinan tres factores normalizados en $[0, 1]$:
   - **Claridad acústica y energía ($C_{\text{clarity}}$):** promedio de claridad NSDF de los frames modulada por la relación señal/silencio (RMS).
   - **Estabilidad de afinación ($C_{\text{stab}}$):** $1 - \min(1, \overline{|\text{cents}|} / 50.0)$ penalizada por dispersión de cents intra-segmento.
   - **Soporte temporal ($C_{\text{dur}}$):** $\text{clamp}(\text{durationMs} / 150.0, 0.25, 1.0)$.
   $$\text{confidence} = \text{clamp}(0.45 \cdot C_{\text{clarity}} + 0.35 \cdot C_{\text{stab}} + 0.20 \cdot C_{\text{dur}}, 0.0, 1.0)$$

---

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos
- **REQ-01:** `TranscriptionSourceMode` (`voice`, `hum`, `whistle`, `instrument`) parametriza un `TranscriptionSourceProfile` uniforme sin duplicar lógica en el pipeline.
- **REQ-02:** Cuando `bpm` es `null`, `UnifiedTranscriptionPipeline` utiliza `estimatedBpm` para cuantizar el `HierarchicalScore`. Si `bpm` se especifica explícitamente, se respeta ese valor por retrocompatibilidad.
- **REQ-03:** `UnifiedTranscriptionResult` expone `estimatedBpm`, `estimatedKey`, `averageConfidence`, `uncertainSpans`, `mode` y `summary`.
- **REQ-04:** `tunner_transcribe_audio` acepta `wavPath` o `wavBase64`, `mode`, `bpm?`, `a4ReferenceHz?`, `timeSignature?`, `loadAsActive?`, carga el `HierarchicalScore` en `ScoreSession` y retorna las métricas completas.
- **REQ-05:** `tunner_transcribe_audio` queda registrada en el perfil `all` y en `--toolset=composition`.

---

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio (`lib/features/transcription/domain/`)
- `TranscriptionSourceMode` y `TranscriptionSourceProfile` en `unified_transcription_pipeline.dart`.
- `UncertainTranscriptionSpan` y campos extendidos en `UnifiedPitchFrame`, `UnifiedTranscriptionSegment` y `UnifiedTranscriptionResult`.

### 4.2 Capa MCP (`lib/mcp/`)
- `ImportersOmrMcpModule` registra `tunner_transcribe_audio` tanto en `_registerTools` como en `registerCompositionToolset`.
- `TunnerMcpBootstrap.registerAll` invoca `ImportersOmrMcpModule(facade: facade).registerCompositionToolset(registry)` cuando `toolset == 'composition'`.

---

## 5. Plan de Pruebas y Validación (QA)

- [x] Pruebas unitarias y de integración MCP en `test/features/transcription/a2_us_7_4_tempo_key_confidence_mcp_test.dart`.
- [x] Verificación de regresión en `test/features/transcription/` y `test/mcp/`.
- [x] Análisis estático con `flutter analyze --no-pub` sin advertencias.
