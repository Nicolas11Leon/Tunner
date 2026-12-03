# Plan de Implementacion: Render Offline Unificado con Stems por Parte Real (A2-US-4.6)

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-A2-US-4-6`
- **Titulo de la Implementacion:** `Render Offline Unificado con Stems Estereo por Parte Real, Pool Dedicado y Codec WAV Canonico con Dither TPDF`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR 0240: Render Offline Unificado, Stems Estereo por Parte y Codec WAV Canonico con Dither TPDF](../04_adrs/0240_unified_offline_render_and_tpdf_wav_codec.md)
- **Documento Funcional Base:**
  - [Especificacion Tecnica: Render Offline Unificado con Stems por Parte Real](../03_technical_specifications/DOC_A2_US_4_6_unified_offline_render.md)
  - [UC-225: Renderizado Offline Unificado con Stems Estereo por Parte Real](../02_use_cases/225_uc_unified_offline_render_stems.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Unificar el pipeline de renderizado offline y exportacion de stems de **Tunner** para que utilice un pool/sesion dedicada del mismo motor TinySoundFont/sintesis que la reproduccion en vivo sin mutar el estado del pool vivo, genere un stem estereo independiente por cada `Part` real de `FullSongScore` (con su programa General MIDI real, banco 0 o banco 128 de percusion y paneo estereo real), soporte exportacion WAV en 16-bit PCM, 24-bit PCM (ambos con dither TPDF) y 32-bit IEEE float sobre un unico codec WAV canonico en `lib/core/audio/domain/`, y respete los instrumentos reales de cada parte en el servidor MCP (`lib/mcp/`).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Unificacion de codecs WAV en `CanonicalWavCodec` + `OfflineWavDecoder` (`lib/core/audio/domain/`), con soporte de codificacion/decodificacion 16-bit PCM, 24-bit PCM (con dither TPDF) y 32-bit IEEE float.
  - Eliminacion de codecs WAV duplicados en `lib/` (`DjMixWavEncoder`, `PcmWavDecoder`, `WavPcmCodec`, y cabeceras privadas duplicadas como `_buildWavHeader` en `StudioMasterCaptureService`).
  - Extension retrocompatible de `Part`, `ExpressiveNote`, `TheoryMeasure` y `FullSongScore` en `lib/core/domain/theory/` para asociar compases, paneo (`pan`), volumen (`volume`) y clave de percusion por parte.
  - Aislamiento de pool offline en `PolyphonicVoicePool.cloneIsolated`, `TinySoundFontFfi.cloneForOfflineRender` y `SoundFontSynthesizerService.createDedicatedOfflineSession` (via contrato puro `IOfflineSynthPoolSession`).
  - Renderizado estereo multiparte en `OfflineScoreWavRenderer` y `StemAudioSynthesizer` (stems estereo por `Part`, mezcla master estereo con ley de paneo de potencia constante y seleccion de formato `WavSampleFormat`).
  - Actualizacion de `SynthDroneMcpModule` (`tunner_synth_score_wav`, `tunner_export_stems_and_midi`, `tunner_polyphonic_render_chord`) para respetar partes, programas GM, bancos, paneo y aislamiento de pool.
- **Excluido (Out-of-Scope):**
  - Exportacion a codecs con perdida externos (MP3/OGG/AAC) que dependan de binarios externos.
  - Cambios en la interfaz grafica Flutter mas alla de compatibilidad con `StemExportConfig`.
  - Modificaciones al motor de captura de microfono en vivo.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x` (null-safety estricto, `strict-casts`, `strict-inference`, `strict-raw-types`).
  - Flutter SDK: Canal estable oficial con soporte de Native Assets (`hook/build.dart`).
  - Libreria nativa existente: `libtunner_audio_engine` (`TinySoundFont` `tsf.h` v0.9 + `miniaudio`) y banco `assets/soundfonts/TimGM6mb.sf2` (A2-US-4.4).
- **Riesgo Tecnologico:**
  - **Introduce dependencias nativas o FFI?** Reutiliza exclusivamente los simbolos C existentes en `tunner_sf2_synth.h` y `TinySoundFontFfi`, sin nuevas dependencias externas.
  - **Afecta el rendimiento del bucle principal de Flutter?** No; el renderizado offline opera en `Isolate.run` desde MCP/servicios asincronos sobre sesiones dedicadas desechables sin tocar el hilo de audio en vivo.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Codec WAV Canonico, Modelo `FullSongScore`/`Part` y Contratos de Pool Aislado)
- [ ] Implementar `WavSampleFormat` y `CanonicalWavCodec` en `lib/core/audio/domain/canonical_wav_codec.dart` integrados con `OfflineWavDecoder`.
- [ ] Implementar generador determinista de dither TPDF ($D = U_1 - U_2 \in [-1, 1]\text{ LSB}$) aplicado exclusivamente en cuantizacion entera (16-bit y 24-bit PCM), sin dither en 32-bit IEEE float.
- [ ] Eliminar codecs WAV duplicados (`dj_mix_wav_encoder.dart`, `pcm_wav_decoder.dart`, `wav_pcm_codec.dart`) y migrar todos sus consumidores en `lib/` y `test/` a `CanonicalWavCodec` / `OfflineWavDecoder`.
- [ ] Extender `Part`, `ExpressiveNote`, `TheoryMeasure` y `FullSongScore` con `pan`, `volume`, `measures`, `partVoices` y `effectiveMidiPitch` de forma retrocompatible.
- [ ] Definir contrato puro `IOfflineSynthPoolSession` y `IOfflineRenderCapableSoundFontService` en `lib/features/audio_synthesizer/domain/`.
- [ ] Implementar `PolyphonicVoicePool.cloneIsolated`.

### Paso 2: Capa de Infraestructura / Datos y Motor Offline
- [ ] Actualizar `TinySoundFontFfi` y `SoundFontSynthesizerService` para retener origen (ruta o bytes) y exponer `createDedicatedOfflineSession` sin mutar `_tinySoundFont` ni `_activePatch`/`_activeBank`.
- [ ] Actualizar `OfflineScoreWavRenderer` para:
  - Usar siempre pools dedicados aislados (`createDedicatedOfflineSession` / `cloneIsolated`) sin `panic()` sobre el pool vivo.
  - Extraer y renderizar `FullSongScore` por cada `Part` con programa GM real, banco real (incluyendo banco 128), y paneo estereo real de potencia constante.
  - Soportar `WavSampleFormat` (16-bit PCM, 24-bit PCM, 32-bit IEEE float).
- [ ] Actualizar `StemAudioSynthesizer` para emitir stems estereo reales por cada `Part` del `FullSongScore` y unificar la exportacion de `HierarchicalScore` eliminando la sintesis transpuesta ficticia en pistas `>= 3` cuando existen partes/SF2 reales.
- [ ] Refactorizar `StudioMasterCaptureService` y `PcmWavSynthesizer` para delegar cabeceras/codificacion a `CanonicalWavCodec`.

### Paso 3: Integracion MCP (`lib/mcp/modules/synth_drone_mcp_module.dart`)
- [ ] Actualizar `tunner_synth_score_wav` y `tunner_export_stems_and_midi` para aceptar `fullScoreJson` (o `scoreJson` con `parts`), `sampleFormat` y propagar el banco TinySoundFont / SoundFont activo hacia un pool dedicado dentro de `Isolate.run`.
- [ ] Aislar `_handlePolyphonicRenderChord` mediante `cloneIsolated`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Escribir primero `test/features/audio_synthesizer/a2_us_4_6_unified_offline_render_test.dart`.
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test test/features/audio_synthesizer/` y pruebas afectadas de arquitectura, core audio, media vault, dj console y MCP.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `0862a72` en la rama `audit2/p4/us-4-4-tinysoundfont-y-banco-gm-con-instrumentos`.
- **Mitigacion Inmediata:**
  - Los constructores y firmas previas de `OfflineScoreWavRenderer` (`renderScoreToWav`, `renderEventsToWav`), `StemAudioSynthesizer.exportStemsAndMidi` y `OfflineWavDecoder.decode` mantienen compatibilidad de firma y valores por defecto (`WavSampleFormat.pcm16`).
  - En caso de regresion, la rama `audit2/p4/us-4-6-render-offline-unificado-con-stems-por` puede revertirse limpiamente antes del merge sin afectar `us-4-4` ni `qa`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md) (Pure Dart en dominio, cero emojis, cero numeros magicos sin documentar).
- [ ] Un unico codec WAV canonico (`CanonicalWavCodec` / `OfflineWavDecoder`) en `lib/core/audio/domain/`, sin codecs WAV duplicados en `lib/`.
- [ ] Render offline en pool dedicado sin alterar estado de `TinySoundFontFfi` o `PolyphonicVoicePool` vivos.
- [ ] Stems estereo independientes por cada `Part` de `FullSongScore` con programa GM real, banco real (incluido banco 128) y paneo real.
- [ ] Exportacion WAV verificada en 16-bit PCM, 24-bit PCM (ambos con dither TPDF) y 32-bit IEEE float.
- [ ] Herramientas MCP respetando instrumentos reales de cada parte.
- [ ] `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-fatal-infos` y `flutter test test/features/audio_synthesizer/` pasando al 100%.
