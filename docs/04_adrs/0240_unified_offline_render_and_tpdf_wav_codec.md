# ADR 0240: Render Offline Unificado, Stems Estereo por Parte y Codec WAV Canonico con Dither TPDF

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.6`, Issue `#346`, `A2-US-4.4`, `ADR 0238`, `ADR 0231`

## Contexto
Tras la integracion de TinySoundFont (`A2-US-4.4`) y el modelo multiparte `FullSongScore` / `Part` (`A2-US-3.5`), la capa de renderizado offline y exportacion de stems presentaba inconsistencias arquitectonicas y acusticas graves:
1. `OfflineScoreWavRenderer` mutaba el `PolyphonicVoicePool` recibido (`pool.panic()` y reescritura de `sampleRate`) y no creaba sesiones dedicadas aisladas para TinySoundFont nativo.
2. `StemAudioSynthesizer.exportStemsAndMidi` ignoraba partes reales de `FullSongScore`, generaba pistas `>= 3` transponiendo artificialmente la melodia de la pista 0 (`0.5x`, `1.5x`, `2.0x`), y exportaba cada stem como archivo WAV mono sin paneo estereo real.
3. Existian multiples implementaciones duplicadas de codecs WAV en `lib/` (`OfflineWavDecoder`, `DjMixWavEncoder`, `PcmWavDecoder`, `WavPcmCodec`, `PcmWavSynthesizer.buildWavHeader` y `_buildWavHeader` privado en `StudioMasterCaptureService`), sin soporte unificado para 16-bit PCM, 24-bit PCM, 32-bit IEEE float ni dither TPDF.
4. El modulo MCP `SynthDroneMcpModule` no propagaba el banco TinySoundFont/SF2 en `tunner_export_stems_and_midi`, ni soportaba renderizado multiparte con instrumentos GM y banco de percusion `128`.

Se evaluaron dos alternativas para resolverlo:
- **(a) Mantener codecs independientes por feature y parchear `StemAudioSynthesizer` solo para `HierarchicalScore`:** Perpetuaria la duplicacion de cabeceras/cuantizacion WAV, la ausencia de dither TPDF y la incompatibilidad con `FullSongScore`.
- **(b) Consolidar un unico codec WAV canonico (`CanonicalWavCodec` + `OfflineWavDecoder`) en `lib/core/audio/domain/`, introducir un contrato de sesion de sintesis aislada (`IOfflineSynthPoolSession`) para reutilizar TinySoundFont/VoicePool sin mutar el estado vivo, y renderizar `FullSongScore` por cada `Part` en estereo real:** Elimina toda duplicacion, garantiza fidelidad timbrica identica entre vivo y offline, y preserva la pureza del dominio.

## Decision
Se adopta la opcion **(b)**:
1. **Codec WAV Canonico Unico (`CanonicalWavCodec` / `OfflineWavDecoder`):** Se centraliza toda codificacion, construccion de cabeceras RIFF/WAVE y decodificacion en `lib/core/audio/domain/canonical_wav_codec.dart` y `lib/core/audio/domain/offline_wav_decoder.dart`. Se soportan `WavSampleFormat.pcm16`, `WavSampleFormat.pcm24` (con dither TPDF $d = U_1 - U_2 \in [-1, 1]\text{ LSB}$ en cuantizacion entera) y `WavSampleFormat.ieeeFloat32` (sin dither). Se eliminan `dj_mix_wav_encoder.dart`, `pcm_wav_decoder.dart` y `wav_pcm_codec.dart` de `lib/`.
2. **Pool / Sesion Dedicada Aislada:** Se introduce `IOfflineSynthPoolSession` y `IOfflineRenderCapableSoundFontService` en `lib/features/audio_synthesizer/domain/`, implementados en `data/` (`SoundFontSynthesizerService` + `TinySoundFontFfi.cloneForOfflineRender`) y en `PolyphonicVoicePool.cloneIsolated`. Todo render offline opera exclusivamente sobre una sesion dedicada desechable, sin tocar las voces activas, ganancia, banco ni frecuencia de muestreo del pool vivo.
3. **Stems Estereo Reales por `Part` de `FullSongScore`:** Se extiende de forma retrocompatible `Part` (`pan`, `volume`, `measures`), `ExpressiveNote` (`midiKey`), `TheoryMeasure` (`partVoices`) y `FullSongScore` (`measuresForPart`) para renderizar un stem estereo (`channels = 2`) independiente por cada parte con su `gmProgram` real, `effectiveBank` (`0` o `128` para percusion) y paneo estereo de potencia constante ($\cos\theta, \sin\theta$).
4. **Fidelidad Instrumental en MCP:** `SynthDroneMcpModule` propaga la configuracion de SoundFont/TinySoundFont hacia `Isolate.run` con sesion dedicada y soporta `FullSongScore` y `WavSampleFormat` en `tunner_synth_score_wav` y `tunner_export_stems_and_midi`.

## Consecuencias
- **Positivas:**
  - Paridad acustica exacta entre el motor vivo (TinySoundFont / `TimGM6mb.sf2` / `PolyphonicVoicePool`) y el renderizado offline sin riesgo de interferir con la reproduccion en tiempo real.
  - Eliminacion completa de codecs WAV redundantes en `lib/`, reduciendo deuda tecnica y garantizando validacion RIFF/WAVE consistente en toda la plataforma.
  - Exportacion profesional multiparte con stems estereo verdaderos, percusion GM banco 128, 24-bit PCM con dither TPDF y 32-bit IEEE float.
- **Negativas / Riesgos:**
  - Crear una instancia dedicada de `TinySoundFontFfi` para un `.sf2` de ~5.7 MiB (`TimGM6mb.sf2`) durante un export offline consume memoria nativa temporal adicional mientras dura el render; se mitiga liberando la sesion inmediatamente en `finally` (`dispose()`).
  - La eliminacion de `DjMixWavEncoder`, `PcmWavDecoder` y `WavPcmCodec` requiere migrar las importaciones de sus consumidores existentes en `lib/` y `test/` hacia `CanonicalWavCodec` / `OfflineWavDecoder`.
