# Especificacion Tecnica: Cuantizacion por Onsets Absolutos sobre PPQ 960 con Tresillos

## Metadatos del Documento

- **ID del Documento:** `DOC-DSP-2026-7.2`
- **Titulo Oficial:** `Cuantizacion por Onsets Absolutos sobre PPQ 960 con Soporte de Tresillos y Ligaduras`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-03`
- **Ultima Modificacion:** `2026-12-03`
- **Fase Asociada:** `Fase 2 - Auditoria 2 (A2-US-7.2 / DSP-08, DSP-24)`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el reemplazo de la cuantizacion nota-a-nota sobre la rejilla legacy de 16 semicorcheas por una cuantizacion por onsets y offsets absolutos sobre la rejilla canonica `PPQ = 960`. La solucion elimina la deriva rítmica acumulada en pasajes largos, suprime el truncamiento artificial a 16 semicorcheas mediante descomposicion en figuras ligadas (`isTiedToNext` / `tiedFromPrevious`), habilita tresillos opcionales (`320` y `160` ticks) y corrige la asignacion de `dt` al estado previo en `LiveTranscriptionEngine`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. **Deriva acumulada:** Cuantizar cada duracion relativa de forma independiente ($\text{round}(\Delta t / \text{msPerTick})$) acumula errores de redondeo sistematicos. Ocho notas de $215\text{ ms}$ a $120\text{ BPM}$ ($1720\text{ ms}$ reales) se redondean a ocho corcheas ($2000\text{ ms}$), generando $+280\text{ ms}$ de desfase; ocho notas de $310\text{ ms}$ ($2480\text{ ms}$) se redondean a $2000\text{ ms}$, acumulando $-480\text{ ms}$ (casi un pulso completo de error).
2. **Tope en 16 semicorcheas:** `RhythmicQuantizer.quantizeDuration` estaba limitado a un maximo de `16` ticks (`3840` ticks en PPQ 960), truncando cualquier nota sostenida mayor a una redonda en 4/4 (p. ej. 6 tiempos = $3000\text{ ms}$ a $120\text{ BPM}$).
3. **Ausencia de ligaduras en particion de compas y subdivisiones compuestas:** Al cruzar la barra de compas o requerir figuras compuestas (p. ej. negra + semicorchea), no se emitian banderas `isTiedToNext` / `tiedFromPrevious`.
4. **Asignacion incorrecta de `dt` en `LiveTranscriptionEngine`:** Al operar con `timestampMs` o `clockMsProvider`, el intervalo `dtMs` transcurrido entre el frame $k-1$ y el frame $k$ se sumaba al candidato nuevo o al silencio posterior en lugar de acreditarse al estado vigente durante `[t_{k-1}, t_k]`.

### 2.2 Fundamento Teorico / Fisico / Musical
Con $\text{PPQ} = 960 = 2^6 \times 3 \times 5$:
- **Conversion temporal absoluta:**
  $$\text{tick}_{960}(t_{\text{ms}}) = \text{msToTicks}(t_{\text{ms}}, \text{TempoMap})$$
- **Rejilla binaria por pulso ($[0..960]$):**
  $$\mathcal{G}_{\text{bin}} = \{0, 120, 240, 360, 480, 600, 720, 840, 960\}$$
- **Rejilla con tresillos opcionales ($[0..960]$):**
  $$\mathcal{G}_{\text{trip}} = \mathcal{G}_{\text{bin}} \cup \{160, 320, 640, 800\}$$
  donde $320 = 960 / 3$ corresponde al tresillo de corchea y $160 = 960 / 6$ al tresillo de semicorchea.
- **Cuantizacion de instante absoluto:**
  $$q(t) = 960 \cdot \lfloor t / 960 \rfloor + \arg\min_{g \in \mathcal{G}} |(t \bmod 960) - g|$$

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `RhythmicQuantizer` debe proveer `quantizeAbsoluteTick960(int rawTick960, {bool allowTriplets = false})`, `quantizeDuration960(int observedTicks960, {bool allowTriplets = true})` sin tope superior en `3840`, y `decomposeDuration960(int durationTicks960, {bool allowTriplets = false})`.
- **REQ-02:** `UnifiedTranscriptionPipeline` y `AudioToScoreTranscriptionEngine` deben cuantizar por onsets y offsets absolutos sobre PPQ 960 (`schemaVersion = 2`, `ticksPerQuarter = 960`), manteniendo la deriva acumulada acotada a $\le \frac{1}{2}$ paso de rejilla independiente del numero de notas.
- **REQ-03:** Las notas con duracion mayor a un compas o no expresables por una unica figura canonica deben dividirse en fragmentos con `isTiedToNext` (`isTied`) y `tiedFromPrevious` (`tieStop`) coherentes.
- **REQ-04:** `LiveTranscriptionEngine.processPitchFrame` en modo timestamp (`timestampMs` o `clockMsProvider`) debe acreditar `dtMs` al estado previo (`_candidate` o `_silenceAccumulatedMs`) antes de procesar la transicion del frame actual.

### 3.2 Casos de Borde y Condiciones de Error
- Notas colapsadas por redondeo (`qEnd <= qStart`): se garantiza al menos el paso minimo de rejilla (`160` con tresillos, `120` binario).
- Tiempos negativos o fuera de orden: se acotan monotonicamente al `timelineCursor960` actual.
- Compatibilidad v1: `VocalScoreConverter` y `LiveTranscriptionEngine` sobre paquetes legacy `ticksPerQuarter = 4` conservan su escala sin romper contratos existentes.

---

## 4. Diseño Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)
- `HierarchicalNote` (`score_tree.dart`): getters `isTiedToNext` y `tiedFromPrevious` sobre `isTied` y `tieStop`.
- `ScoreEditorOperations` (`score_editor_domain.dart`): parametro opcional `tieStop` en `insertOrUpdateNote`.
- `RhythmicQuantizer` (`live_transcription_engine.dart`): rejillas binaria y de tresillos en PPQ 960, cuantizacion absoluta y descomposicion canonica sin limite de 16 semicorcheas.
- `LiveTranscriptionEngine`: acreditacion de `dtMs` al estado previo en modo timestamp y soporte PPQ 960 / ligaduras al cruzar compas.
- `UnifiedTranscriptionPipeline` y `AudioToScoreTranscriptionEngine`: cuantizacion por onsets absolutos sobre PPQ 960 con `allowTriplets` opcional.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad:** $O(N)$ sobre el numero de segmentos $N$, con busqueda de rejilla en tiempo constante $O(|\mathcal{G}|)$ ($|\mathcal{G}| \le 13$ por pulso).
- **Memoria:** Sin asignaciones en bucles de audio PCM; listas de eventos proporcionales al numero de notas finales.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Prueba de reproduccion previa del defecto (`a2_us_7_2_absolute_onset_quantization_ppq960_test.dart`).
- [ ] Validacion de deriva nula en secuencias de 16+ notas con jitter temporal.
- [ ] Validacion de redondas y notas largas (> 16 semicorcheas) ligadas entre compases y dentro del compas.
- [ ] Validacion de tresillos (`320` y `160` ticks) con `allowTriplets: true` vs `false`.
- [ ] Validacion de asignacion de `dt` al estado previo en `LiveTranscriptionEngine`.

---

## 7. Referencias Tecnicas y Bibliografia

1. Especificacion de resolucion `PPQ = 960` en `lib/core/domain/theory/timing_constants.dart`.
2. `AGENTS.md` - Reglas de arquitectura limpia y no-numeros magicos.
