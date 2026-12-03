# Documentacion Tecnica: Render Offline Unificado con Stems por Parte Real (A2-US-4.6)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-6`
- **Titulo Oficial:** `Motor Unificado de Renderizado Offline con Aislamiento de Pool, Stems Estereo por Parte Real y Codec WAV Canonico con Dither TPDF`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la unificacion del subsistema de renderizado offline y exportacion de stems/WAV en **Tunner** (`A2-US-4.6`, Historia `#346`). Hasta ahora, el renderizado offline presentaba fragmentacion de codecs WAV en multiples modulos, mutacion destructiva del pool polifonico vivo (`panic()` y reescritura de `sampleRate`), stems individuales forzados a mono, pistas `>= 3` sintetizadas mediante una melodia transpuesta artificialmente y herramientas MCP que ignoraban los instrumentos SoundFont reales de la partitura.

La arquitectura unificada introduce tres pilares: (1) ejecucion de todo renderizado offline en un pool o sesion dedicada aislada usando exactamente el mismo motor TinySoundFont / sintesis configurado en vivo sin alterar ninguna voz activa ni parametro del pool vivo; (2) renderizado estereo independiente por cada `Part` de un `FullSongScore` con su programa General MIDI real, banco (`0` o `128` para percusion) y paneo estereo de potencia constante real; y (3) consolidacion de toda lectura y escritura RIFF/WAVE en un unico codec canonico puro (`CanonicalWavCodec` + `OfflineWavDecoder`) en `lib/core/audio/domain/`, con soporte para 16-bit PCM, 24-bit PCM (cuantizacion entera con dither TPDF) y 32-bit IEEE float.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
La auditoria de arquitectura detecto cinco deficiencias criticas en el camino de exportacion offline:
1. **Mutacion del pool en vivo:** `OfflineScoreWavRenderer._renderEventsWithVoicePool` invocaba `pool.panic()` y sobreescribia `pool.sampleRate`, interrumpiendo cualquier nota en curso del usuario. Igualmente, `SynthDroneMcpModule` no aislaba el sintetizador SF2 nativo ni el pool polifonico.
2. **Pistas `>= 3` falsas y stems mono:** `StemAudioSynthesizer.exportStemsAndMidi` derivaba las pistas `i >= 2` re-sintetizando la melodia de la pista 0 escalada por factores fijos (`0.5`, `1.5`, `2.0`), e invocaba `floatBufferToWav` produciendo stems mono en lugar de stems estereo con paneo real.
3. **Ausencia de soporte `FullSongScore`:** Aunque `FullSongScore` y `Part` modelan partes multipista con `gmProgram`, `bank` (`128` para percusion) y `staves`, el renderizador offline solo aceptaba `HierarchicalScore` monopartitura.
4. **Codecs WAV duplicados y sin dither:** Coexistian `OfflineWavDecoder`, `DjMixWavEncoder`, `PcmWavDecoder`, `WavPcmCodec`, `PcmWavSynthesizer.buildWavHeader` y `_buildWavHeader` en `StudioMasterCaptureService`, todos sin soporte unificado de 24-bit PCM, 32-bit IEEE float ni dither TPDF en cuantizacion entera.
5. **MCP sin timbre real:** `tunner_export_stems_and_midi` no transmitia el servicio/banco SoundFont activo ni respetaba los programas GM por parte, y `tunner_synth_score_wav` fallaba silenciosamente hacia sintesis aditiva cuando `SoundFontSynthesizerService` usaba TinySoundFont nativo.

### 2.2 Fundamento Teorico / Fisico / Musical
1. **Dither TPDF (Triangular Probability Density Function):**
   Al cuantizar una muestra normalizada $x \in [-1, 1]$ a un entero con signo de $B \in \{16, 24\}$ bits (escala $S_B = 2^{B-1} - 1$), el truncamiento o redondeo directo introduce distorsion armonica correlacionada con la senal y modulacion de ruido en senales de baja amplitud. Sumando un ruido blanco de distribucion triangular antes del redondeo:
   $$d = U_1 - U_2, \quad U_1, U_2 \stackrel{\text{i.i.d.}}{\sim} \mathcal{U}[0, 1)$$
   la densidad de probabilidad es $p(d) = 1 - |d|$ para $d \in [-1, 1]$ en unidades de 1 LSB, con media $E[d] = 0$ y varianza $\text{Var}(d) = \frac{1}{6}\text{ LSB}^2$. Por el teorema de Lipshitz-Vanderkooy-Wannamaker, el dither TPDF desacopla tanto el primer momento (media) como el segundo momento (varianza) del error de cuantizacion respecto a la senal de entrada.
   - Para 16-bit PCM: $S_{16} = 32767$, rango $[-32768, 32767]$.
   - Para 24-bit PCM: $S_{24} = 8388607$, rango $[-8388608, 8388607]$.
   - Para 32-bit IEEE float (`audioFormat = 3`): representacion continua IEEE 754 `binary32`; no se aplica dither.

2. **Ley de Paneo Estereo de Potencia Constante (Equal-Power Pan Law):**
   Para una posicion panoramica normalizada $p_{\text{raw}} \in [-1.0, +1.0]$ (`-1.0` izquierda extrema, `0.0` centro, `+1.0` derecha extrema):
   $$\theta = \frac{p_{\text{raw}} + 1}{2} \cdot \frac{\pi}{2} \in \left[0, \frac{\pi}{2}\right]$$
   $$g_L(\theta) = \cos(\theta), \quad g_R(\theta) = \sin(\theta)$$
   Cumpliendo invariablemente $g_L^2(\theta) + g_R^2(\theta) = 1$ en todo el campo estereo.

3. **Conversion de Ticks PPQ 960 a Tiempo Continuo:**
   Las partituras `FullSongScore` utilizan la resolucion canonica `ppq = 960` ticks por negra y `TempoMap` mediante `ticksToMs(tick960, tempoMap) / 1000.0`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Pool Dedicado Aislado):** Toda operacion de render offline sobre TinySoundFont o `PolyphonicVoicePool` debe operar sobre una instancia/sesion dedicada creada para ese render y liberada al finalizar (`dispose()`), preservando intactos `activeVoiceCount`, `sampleRate`, `activeBank`, `activePatch` y colas del pool en vivo.
- **REQ-02 (Stems Estereo Independientes por `Part`):** Dado un `FullSongScore` con $N$ instancias de `Part` (incluyendo $N \ge 3$ y partes de percusion con `bank = 128` o `channel = 9`), el renderizador debe producir $N$ archivos WAV estereo (`channels = 2`) independientes, cada uno sintetizado con el `gmProgram`, `effectiveBank`, notas propias de la parte y paneo `pan` real, sin recurrir a transposicion de melodia ni downmix mono.
- **REQ-03 (Mixdown Master Estereo):** El mixdown maestro suma las salidas estereo de todas las partes (aplicando `volume`, `pan`, mute/solo de consola si aplica) y protege la cuantizacion mediante limitacion suave opcional (`tanh` en `[-1.0, 1.0]`).
- **REQ-04 (Formatos WAV y Dither TPDF):** `CanonicalWavCodec` debe codificar y decodificar exactamente los tres formatos canonicos: `pcm16` (16-bit PCM, format=1, con dither TPDF), `pcm24` (24-bit PCM, format=1, con dither TPDF) e `ieeeFloat32` (32-bit float, format=3, sin dither).
- **REQ-05 (Codec WAV Unico en `lib/`):** Se eliminan `DjMixWavEncoder`, `PcmWavDecoder`, `WavPcmCodec` y constructores privados de cabecera WAV duplicados. Toda la base de codigo en `lib/` utiliza `CanonicalWavCodec` / `OfflineWavDecoder`.
- **REQ-06 (Fidelidad Instrumental en MCP):** `tunner_synth_score_wav` y `tunner_export_stems_and_midi` en `SynthDroneMcpModule` deben respetar los programas GM, bancos y paneo reales de cada parte tanto para `HierarchicalScore` como para `FullSongScore`, ejecutando TinySoundFont o el motor configurado dentro de un `Isolate` con sesion dedicada.

### 3.2 Casos de Borde y Condiciones de Error
- **Partitura sin notas o compases vacios:** Se emite silencio digital valido (con cabecera RIFF/WAVE integra) de duracion minima segura (`>= 1.0 s`).
- **Preset SF2 inexistente en modo TinySoundFont nativo:** Propagacion explicita de `TinySoundFontPresetNotFoundException` sin fallback silencioso.
- **Muestras no finitas (`NaN`/`Infinity`) en entrada del codec:** Saneamiento determinista a `0.0` antes de cuantizacion o escritura `float32`.
- **Buffer WAV truncado o corrupto:** `OfflineWavDecoder.decode` y `validateStrict` lanzan `FormatException`; `CanonicalWavCodec.decodeMonoFloat32OrEmpty` retorna `Float32List(0)`.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/core/audio/domain/` y `lib/core/domain/theory/`)
- **`lib/core/audio/domain/canonical_wav_codec.dart`:** Define `WavSampleFormat` (`pcm16`, `pcm24`, `ieeeFloat32`) y `CanonicalWavCodec` (construccion de cabeceras RIFF/WAVE, codificacion mono/estereo/multicanal con dither TPDF en enteros y float32 sin dither, decodificacion delegada a `OfflineWavDecoder`, extraccion de picos `extractPeaks`).
- **`lib/core/audio/domain/offline_wav_decoder.dart`:** Decodificador canonico compartido (`DecodedWavAudio`, `OfflineWavDecoder`) exportando `canonical_wav_codec.dart`.
- **`lib/core/domain/theory/` (`part.dart`, `expressive_note.dart`, `theory_measure.dart`, `full_song_score.dart`):** Extension retrocompatible de `Part` (`pan`, `volume`, `measures`, `isPercussion`, `effectiveBank`), `ExpressiveNote` (`midiKey`, `effectiveMidiPitch`), `TheoryMeasure` (`partVoices`) y `FullSongScore.measuresForPart(part)`.
- **`lib/features/audio_synthesizer/domain/offline_score_wav_renderer.dart`:** Contratos puros `IOfflineSynthPoolSession`, `IOfflineRenderCapableSoundFontService`, `StereoRenderBuffer`, `FullSongPartRenderResult`, `FullSongRenderResult` y metodos `extractPartEvents`, `renderPartStereoSamples`, `renderFullSongStereo`, `renderFullSongToWav`.
- **`lib/features/audio_synthesizer/domain/stem_audio_synthesizer.dart`:** Metodos `exportFullSongStemsAndMidi` y `exportStemsAndMidi` actualizados para generar stems estereo por parte real en `WavSampleFormat` configurable.

### 4.2 Capa de Infraestructura / Datos (`lib/features/audio_synthesizer/data/` y `lib/mcp/`)
- **`tiny_soundfont_ffi.dart`:** Retiene origen (`_sourceFilePath` / `_sourceBytes`) y expone `cloneForOfflineRender` para crear instancias nativas dedicadas aisladas.
- **`soundfont_synthesizer_service.dart`:** Implementa `IOfflineRenderCapableSoundFontService.createDedicatedOfflineSession` creando un `TinySoundFontFfi` independiente (o sesion SF2 Pure Dart aislada) sin alterar la instancia viva ni su estado.
- **`lib/mcp/modules/synth_drone_mcp_module.dart`:** Soporta `fullScoreJson`, `sampleFormat`, propagacion de TinySoundFont/SF2 en `Isolate.run` con sesion dedicada, y clonado aislado en `tunner_polyphonic_render_chord`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Aislamiento de Hilo de Audio:** Cero llamadas bloqueantes ni mutaciones de estado sobre instancias vivas de `TinySoundFontFfi` o `PolyphonicVoicePool`.
- **Consumo de Memoria:** Renderizado por bloques (`blockSize = 1024` frames) reutilizando buffers de trabajo preasignados dentro de la sesion offline dedicada y liberacion determinista (`dispose()` en `finally`).
- **Precision Cuantizada:** SNR teorica >= 96 dB en 16-bit PCM con dither TPDF y >= 144 dB en 24-bit PCM con dither TPDF; rango dinamico completo sin error de cuantizacion en 32-bit IEEE float.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/features/audio_synthesizer/a2_us_4_6_unified_offline_render_test.dart`:
  - Render offline en pool dedicado sin alterar estado ni voces del pool vivo (`TinySoundFontFfi` y `PolyphonicVoicePool`).
  - Stems estereo independientes por cada `Part` del `FullSongScore` (>= 3 partes incluyendo percusion banco 128) con programa GM real y paneo real, diferenciando timbres, notas y canales L/R.
  - Exportacion WAV 16-bit PCM, 24-bit PCM y 32-bit IEEE float, verificando cabeceras, resolucion, ausencia de dither en float32 y presencia estadistica de dither TPDF en 16/24-bit PCM.
  - Verificacion de eliminacion de codecs WAV duplicados en `lib/`.
  - Verificacion E2E del export MCP (`tunner_synth_score_wav` y `tunner_export_stems_and_midi`) respetando instrumentos reales por parte.
- [ ] `dart format --output=none --set-exit-if-changed`
- [ ] `flutter analyze --no-fatal-infos`
- [ ] `flutter test test/features/audio_synthesizer/`

---

## 7. Referencias Tecnicas y Bibliografia

1. *Lipshitz, S. P., Wannamaker, R. A., & Vanderkooy, J. (1992). "Quantization and Dither: A Theoretical Survey". Journal of the Audio Engineering Society (JAES), 40(5), 355-375.*
2. *Multimedia Programming Interface and Data Specifications 1.0 (RIFF/WAVE), Microsoft & IBM.*
3. *SoundFont Technical Specification 2.04*, Creative Technology Ltd. / E-mu Systems.
4. *General MIDI Level 1 Specification*, MIDI Manufacturers Association (MMA).
