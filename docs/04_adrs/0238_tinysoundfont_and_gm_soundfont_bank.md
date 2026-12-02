# ADR 0238: Integracion de TinySoundFont y Banco General MIDI Real (`TimGM6mb.sf2`)

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.4`, Issue `#344`, Decision `D-3` de Auditoria Forense v2, `ADR 0237`

## Contexto
La auditoria forense v2 (hallazgos `SYN-37`, `SYN-39`, `SYN-41`, `SYN-42`, `SYN-46`) documento las limitaciones del sintetizador SoundFont en Dart puro (`Sf2Parser` + `Sf2WavetableOscillator`):
1. El banco integrado (`TunnerAcousticSoundFontBank`) generaba unicamente tonos procedurales limitados (5 timbres) sin cobertura General MIDI (128 programas melodicos ni banco 128 de percusión).
2. El oscilador SF2 en Dart carecia de soporte completo de la especificacion SoundFont 2.04: capas multiples por rango de velocidad/tecla (*keyRange*/*velRange*), enlaces de muestras estereo (`sampleLink`), filtros paso-bajo resonantes por voz, LFOs de modulacion/vibrato, y generadores globales con herencia preset-instrumento y valores por defecto SF2 2.04.
3. No existia validacion estricta ante presets inexistentes en la ruta de seleccion/sintesis, recurriendo a fallbacks silenciosos.

Se evaluaron dos alternativas:
- **(a) Reimplementar un motor SF2 2.04 completo en Dart puro:** Alto costo de mantenimiento, ausencia de ejecucion segura en el hilo de audio C11 (`miniaudio`) y duplicacion de logica de sintesis ya resuelta en C.
- **(b) Integrar TinySoundFont (`tsf.h` v0.9, licencia MIT) en `libtunner_audio_engine` (C11) junto al banco General MIDI `TimGM6mb.sf2` (licencia GPL-2.0) y exponerlo via `dart:ffi`:** Sintesis SF2 2.04 completa y probada, renderizado estereo determinista sin asignaciones durante el callback de audio (usando `tsf_set_max_voices` + cola SPSC de notas) e integracion directa como fuente *pull* (`TunnerTrackPullCallback`) en el grafo `miniaudio` de `A2-US-4.2`.

## Decision
Se adopta la opcion **(b)**:
1. Incorporar `native/engine/third_party/tsf.h` (TinySoundFont v0.9, licencia MIT) en el modulo nativo `tunner_audio_engine`, envuelto por `native/engine/tunner_sf2_synth.h` y `native/engine/tunner_sf2_synth.c`.
2. Incluir el banco General MIDI completo `assets/soundfonts/TimGM6mb.sf2` (128 programas melodicos en banco 0 + banco 128 de percusión, licencia GPL-2.0 documentada en `assets/soundfonts/LICENSE_TimGM6mb.txt`) registrado en `pubspec.yaml`.
3. Exponer `TinySoundFontFfi` en `lib/features/audio_synthesizer/data/tiny_soundfont_ffi.dart` e integrarlo en `SoundFontSynthesizerService` / `AudioSynthesizerService` cuando se solicite un banco SF2 real.
4. Prohibir fallbacks silenciosos ante presets inexistentes: tanto la API C (`TUNNER_SF2_ERR_PRESET_NOT_FOUND = -2`) como el wrapper Dart lanzan o retornan un error explicito si `(bank, preset)` no existe en el SoundFont cargado.

## Consecuencias
- **Positivas:**
  - Soporte real de los 128 instrumentos General MIDI y kits de percusión (banco 128) 100% offline-first dentro del binario local.
  - Renderizado estereo autentico con capas, filtros paso-bajo, envolventes ADSR/AHDSR, LFOs y generadores SF2 2.04 manejados por TinySoundFont.
  - Conexion directa como fuente *pull* nativa a las pistas de `TunnerAudioEngine` (`A2-US-4.2`) sin copias de buffers por `Stream` de Dart.
- **Negativas / Riesgos:**
  - `TimGM6mb.sf2` tiene licencia GPL-2.0 y tamano aproximado de 5.7 MiB en los assets de la aplicacion; debe documentarse explicitamente en `assets/soundfonts/LICENSE_TimGM6mb.txt` y mantenerse aislado como dato SoundFont de terceros.
  - Si la aplicacion se distribuye en tiendas cerradas incompatibles con GPL-2.0 para el asset incluido, el diseno permite sustituir `TimGM6mb.sf2` por otro banco GM libre (CC0/MIT) sin modificar codigo C ni Dart.
