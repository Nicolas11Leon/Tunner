# Documentacion Tecnica: A2-US-3.4 Nucleo Temporal PPQ 960, Duraciones, Compases Aditivos, TempoMap y Migrador

## Metadatos del Documento

- **ID del Documento:** `DOC-THEORY-2026-334`
- **Titulo Oficial:** Especificacion del Nucleo Temporal PPQ 960, Duraciones Racionales, Compases Aditivos, TempoMap, KeyMap, Anacrusa y Migrador de Proyectos
- **Estado:** Approved
- **Fecha de Creacion:** 2026-12-02
- **Ultima Modificacion:** 2026-12-02
- **Fase Asociada:** Fase 3
- **Autor / Revisor Principal:** Equipo de Arquitectura Tunner

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el nucleo temporal canonico en Dart puro (`lib/core/domain/theory/`) basado en una resolucion fija de `ppq = 960` pulsos por negra (Pulses Per Quarter Note). El modelo reemplaza la rejilla entera legacy de semicorcheas (`1/16`, 4 ticks por negra) que colapsaba compases de denominador 32 a `0` ticks, impedia representar tresillos, quintillos, fusas y doble puntillo, y mantenia formulas de tempo divergentes entre metronomo, playback, transcripcion y exportador MIDI. Adicionalmente, especifica el migrador determinista con `schemaVersion` y respaldo `.bak` reversible para partituras `HierarchicalScore` y paquetes `.tunner`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema

La auditoria forense v2 (`TH-02`, `DSP-11`, `DSP-12`, `SYN-15`, `SEC-05`) documento las siguientes deficiencias estructurales:
1. **Colapso en `TimeSignature.totalTicks`:** La formula legacy `numerator * (16 ~/ denominator)` producia `4 * (16 ~/ 32) = 0` para compases como `4/32` y fallaba en representar compases aditivos (`3+2+2/8`) o pulsos compuestos explicitos (negra con puntillo en `6/8`, `9/8`, `12/8`).
2. **Ausencia de subdivisiones y tuplas:** La rejilla entera de 1/16 (4 ticks por negra) no puede dividir la negra en 3 (tresillos), 5 (quintillos), 8 (fusas) ni aplicar doble puntillo ($7/4$ de la figura base) sin error de cuantizacion.
3. **Formulas de tempo duplicadas:** El metronomo (`MetronomeService`, `OfflineMetronomeTrackGenerator`, `StudioMasterClockService`), el secuenciador de playback (`ScorePlaybackCoordinator`, `StemAudioSynthesizer`, `OfflineScoreWavRenderer`), los motores de transcripcion (`LiveTranscriptionEngine`, `PolyphonicTranscriptionEngine`, `AudioToScoreTranscriptionEngine`), el editor (`ScoreEditorController`, `TunerViewModel`), el interprete DSL y `CanonicalMidiExporter` calculaban milisegundos o microsegundos por tick de forma aislada y sin soporte de cambios de tempo (`TempoMap`).
4. **Ausencia de versionado de esquema:** Ni `HierarchicalScore` ni `TunnerProjectManifestEntity` ni `TunnerProjectPackage` declaraban un campo `schemaVersion` para migrar de la rejilla 1/16 al estandar `ppq = 960` de forma segura y reversible.

### 2.2 Fundamento Teorico / Matematico (AGENTS §5.3)

#### 2.2.1 Constante Canonica `ppq = 960`

Se adopta $\text{PPQ} = 960$ pulsos por negra. Su descomposicion prima es:

$$960 = 2^6 \times 3 \times 5 = 64 \times 15$$

Esta factorizacion garantiza division entera exacta para todas las subdivisiones requeridas de la negra:

| Divisor $d$ | Figura / Tupla respecto a negra | Ticks exactos ($960 / d$) |
|---|---|---|
| 2 | Corchea | 480 |
| 3 | Tresillo de corchea | 320 |
| 4 | Semicorchea | 240 |
| 5 | Quintillo de semicorchea | 192 |
| 6 | Seisillo de semicorchea | 160 |
| 8 | Fusa (1/32) | 120 |
| 10 | Decillo de fusa | 96 |
| 12 | Tresillo de fusa | 80 |
| 15 | Grupo irregular 15:8 | 64 |
| 16 | Semifusa (1/64) | 60 |
| 32 | Garrapatea (1/128) | 30 |

#### 2.2.2 Duracion Musical Racional (`MusicalDuration`)

Para una figura base con denominador $d \in \{1, 2, 4, 8, 16, 32, 64, 128\}$, numero de puntillos $p \in \{0, 1, 2\}$ y tupla opcional $(a:n)$ (`actualNotes`:`normalNotes`):

$$\text{baseTicks}(d) = \frac{4 \cdot \text{PPQ}}{d}$$

$$\text{dottedTicks}(d, p) = \text{baseTicks}(d) \cdot \frac{2^{p+1} - 1}{2^p}$$

$$\text{ticks}(d, p, a, n) = \text{dottedTicks}(d, p) \cdot \frac{n}{a}$$

En particular, para doble puntillo ($p = 2$) el factor es $\frac{7}{4}$:
- Negra con doble puntillo: $960 \times \frac{7}{4} = 1680$ ticks.
- Corchea con doble puntillo: $480 \times \frac{7}{4} = 840$ ticks.
- Semicorchea con doble puntillo: $240 \times \frac{7}{4} = 420$ ticks.
- Fusa con doble puntillo: $120 \times \frac{7}{4} = 210$ ticks.

#### 2.2.3 Compas (`TimeSignature`) y Anacrusa (`Anacrusis`)

Para un compas con grupos aditivos $G = [g_1, g_2, \dots, g_k]$ y denominador $D$:

$$N = \sum_{i=1}^{k} g_i, \qquad \text{totalTicks} = \frac{N \cdot 4 \cdot \text{PPQ}}{D}$$

- Ejemplo `4/32`: $N = 4, D = 32 \implies \text{totalTicks} = \frac{4 \cdot 4 \cdot 960}{32} = 480$ ticks.
- Ejemplo `3+2+2/8`: $G = [3, 2, 2], N = 7, D = 8 \implies \text{totalTicks} = 3360$ ticks, con pulsos en ticks $[0, 1440, 2400]$ y duraciones por pulso $[1440, 960, 960]$.
- Ejemplo `6/8`: pulso explicito de negra con puntillo ($1440$ ticks), 2 pulsos por compas (`[0, 1440]`).
- Anacrusa de duracion $T_{\text{pickup}} \in (0, T_{\text{bar}}]$: el compas 0 inicia en tick $0$ con longitud $T_{\text{pickup}}$ y deficit inicial $T_{\text{bar}} - T_{\text{pickup}}$; el compas $m \ge 1$ inicia en $T_{\text{pickup}} + (m - 1) \cdot T_{\text{bar}}$.

#### 2.2.4 Conversion Unica `ticksToMs(tick, tempoMap)`

Sea un `TempoMap` ordenado de eventos $(t_i, B_i, u_i, c_i)$ con $t_0 = 0$, tempo nominal $B_i > 0$ por unidad de pulso $u_i$ (en ticks) y tipo de curva $c_i \in \{\text{step}, \text{linear}\}$. La tasa efectiva en negras por minuto es:

$$B_{\text{quarter}, i} = B_i \cdot \frac{u_i.\text{ticks}}{\text{PPQ}}$$

- Para un tramo constante (`step`) sobre un intervalo de longitud $\Delta \tau = t_{\text{fin}} - t_{\text{ini}}$:

$$\Delta t_{\text{ms}} = \frac{\Delta \tau \cdot 60\,000}{B_{\text{quarter}, i} \cdot \text{PPQ}}$$

- Para una rampa lineal (`linear`) desde $(t_i, B_i)$ hasta $(t_{i+1}, B_{i+1})$ con $B_{i+1} \neq B_i$:

$$\Delta t_{\text{ms}}(t) = \int_{t_i}^{t} \frac{60\,000}{\text{PPQ} \cdot B(s)}\,ds = \frac{60\,000 \cdot (t_{i+1} - t_i)}{\text{PPQ} \cdot (B_{\text{q}, i+1} - B_{\text{q}, i})} \ln\left(\frac{B_{\text{q}}(t)}{B_{\text{q}, i}}\right)$$

#### 2.2.5 Factor de Migracion `ticks16 -> ticks960`

En la rejilla legacy de `HierarchicalScore`, la negra equivale a $4$ sub-ticks (y la redonda en `4/4` equivale a $16$ sub-ticks). En el estandar $\text{PPQ} = 960$, la negra equivale a $960$ ticks (y la redonda equivale a $3840$ ticks). Por lo tanto, la transformacion que preserva exactamente la duracion musical y el resultado de `ticksToMs` es:

$$\text{ticks}_{960} = \text{ticks}_{16} \times \frac{\text{PPQ}}{4} = \text{ticks}_{16} \times 240$$

*(Nota de correccion respecto al borrador del plan maestro: la expresion `ticks16 * 60` dividia $960 / 16 = 60$ confundiendo ticks por redonda con ticks por negra; aplicar `60` convertiria cada negra legacy de `4` ticks en `240` ticks = semicorchea en PPQ 960, acelerando 4 veces la partitura e invalidando `isValidMeasure` frente a `totalTicks = 3840`. El factor exacto para `ppq = 960` es `240`.)*

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** `ppq = 960` definido como constante canonica en `lib/core/domain/theory/timing_constants.dart`.
- **REQ-02:** `MusicalDuration(base, dots, tuplet)` con validacion estricta de `dots` en `[0..2]`, soporte de `thirtySecond` (fusas), `sixtyFourth` (semifusas), doble puntillo y tuplas arbitrarias.
- **REQ-03:** `TimeSignature` con soporte de compases simples, compuestos (`6/8`, `9/8`, `12/8` con pulso de negra con puntillo), denominadores hasta 32 (`4/32` = `480` ticks, nunca `0`) y aditivos (`3+2+2/8` = `3360` ticks con pulsos `[1440, 960, 960]`).
- **REQ-04:** `TempoMap`, `KeyMap`, `Anacrusis` y funcion unica `ticksToMs(int tick, TempoMap tempoMap)` junto con `tickDurationToMs` y `msToTicks`.
- **REQ-05:** Unificacion de metronomo, playback, transcripcion y MIDI sobre `ticksToMs`.
- **REQ-06:** Migrador determinista de `HierarchicalScore` y archivos `.tunner` (formato ZIP `PK\x03\x04` y binario `TUNP`) con `schemaVersion = 2`, respaldo `<ruta>.bak` antes de sobrescribir y restauracion reversible desde `.bak`.

### 3.2 Casos de Borde y Condiciones de Error

- `dots < 0` o `dots > 2`: lanza `RangeError`.
- `TupletRatio` con `actualNotes <= 0` o `normalNotes <= 0`: lanza `ArgumentError`.
- `TimeSignature` con denominador `<= 0` o no potencia de 2 o grupo aditivo `<= 0`: lanza `ArgumentError`.
- `TempoEvent` con `bpm <= 0` o no finito o `tick < 0`: lanza `ArgumentError`.
- Archivo `.tunner` ya en `schemaVersion >= 2`: migracion idempotente sin sobreescribir el `.bak` existente.

---

## 4. Diseño Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)

- `lib/core/domain/theory/`: Dart puro, cero dependencias de Flutter UI, `dart:io`, `dart:isolate`, plugins o `lib/features/`.
  - `timing_constants.dart`: `ppq = 960`, `legacyTicksPerQuarter = 4`, `legacyTickToPpq960Factor = 240`.
  - `musical_duration.dart`: `NoteDurationBase`, `TupletRatio`, `MusicalDuration`.
  - `time_signature.dart`: `TimeSignature` (simple, compuesto con pulso explicito, aditivo).
  - `tempo_map.dart`: `TempoCurveType`, `TempoEvent`, `TempoMap`, `ticksToMs`, `tickDurationToMs`, `msToTicks`.
  - `key_map.dart`: `KeyMode`, `KeyChange`, `KeyMap`.
  - `anacrusis.dart`: `Anacrusis`.
  - `theory.dart`: barrel de exportacion pura.
- `lib/features/sheet_music/domain/score_tree.dart`: agrega `schemaVersion` (default `1` para compatibilidad legacy, `2` para PPQ 960), `ticksPerQuarter` (`4` o `960`), `tempoMap`, `keyMap`, `anacrusis`, y corrige `4/32` sin colapsar a `0`.
- `lib/features/sheet_music/domain/hierarchical_score_migrator.dart`: migracion pura `HierarchicalScore` v1 -> v2 y rollback v2 -> v1.
- `lib/core/packaging/domain/tunner_project_migrator.dart`: migracion pura de manifiesto y `scoreJson` en paquetes `.tunner`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

- `lib/core/packaging/infrastructure/tunner_package_file_migrator.dart` y `lib/features/project_format/data/tunner_project_file_migrator.dart`: lectura/escritura atomica en disco con `.bak` reversible y despacho por magic bytes (`PK\x03\x04` vs `TUNP`).
- Consumidores unificados sobre `ticksToMs`:
  - Metronomo: `MetronomeService`, `OfflineMetronomeTrackGenerator`, `StudioMasterClockService`.
  - Playback: `ScorePlaybackCoordinator`, `StemAudioSynthesizer`, `OfflineScoreWavRenderer`, `ScoreEditorController`, `TunnerDslInterpreter`.
  - Transcripcion: `LiveTranscriptionEngine`, `PolyphonicTranscriptionEngine`, `AudioToScoreTranscriptionEngine`.
  - MIDI: `CanonicalMidiExporter`, `MidiScoreParser`.

### 4.3 Capa de Presentacion (Presentation Layer)

- `lib/features/tuner/presentation/tuner_viewmodel.dart`: reemplazo de formulas inline `60000.0 / _bpm / 4.0` por `ticksToMs`.

---

## 5. Criterios de Rendimiento y Benchmarking

- Cero busy-waiting en servicios de reloj y metronomo.
- Calculo `ticksToMs` de complejidad $O(\log K)$ o $O(K)$ sobre eventos de `TempoMap` sin asignaciones en rutas criticas de audio.
- Cero violaciones de fronteras en `import_graph_architecture_test.dart`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Pruebas unitarias en `test/core/domain/theory/a2_us_3_4_ppq_960_timing_test.dart` reproduciendo defectos y validando el nuevo nucleo, unificacion y migracion `.bak`.
- [x] Suites afectadas de score, metronomo, playback, MIDI, transcripcion, packaging y arquitectura en verde.
- [x] `flutter analyze --no-pub` con 0 issues.

---

## 7. Referencias Tecnicas y Bibliografia

1. Standard MIDI Files 1.0 Specification (MMA) - Division PPQN y Meta-Event `0x51` Set Tempo.
2. MusicXML 4.0 Specification (W3C) - `<divisions>`, `<time>`, `<time-modification>`.
3. `docs/05_audits/2026-11-29_auditoria_forense_integral_v2.md` (`TH-02`, `DSP-11`, `DSP-12`, `SYN-15`, `SEC-05`).
