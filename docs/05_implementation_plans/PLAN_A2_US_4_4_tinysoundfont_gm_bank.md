# Plan de Implementacion: TinySoundFont y Banco GM con Instrumentos Reales (A2-US-4.4)

- **ID del Plan:** `PLAN-FASE4-AUDIO-2026-04-4`
- **Titulo de la Implementacion:** `Integracion de TinySoundFont (tsf.h v0.9) y Banco General MIDI Real (TimGM6mb.sf2) en tunner_audio_engine y Servicios SoundFont`
- **Fase del Proyecto:** `Fase 4`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0238_tinysoundfont_and_gm_soundfont_bank.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_4_4_tinysoundfont_gm_bank.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Dotar a **Tunner** de sintesis instrumental SoundFont 2.04 realista y offline-first mediante la integracion de **TinySoundFont** (`tsf.h` v0.9) en C11 dentro de `tunner_audio_engine` junto al banco General MIDI completo `assets/soundfonts/TimGM6mb.sf2` (128 programas melodicos + banco 128 de percusión), enlazado via `dart:ffi` (`TinySoundFontFfi`) e integrado con `SoundFontSynthesizerService`, `IAudioSynthesizerService` y el grafo *pull* de `TunnerAudioEngine` (`A2-US-4.2`), garantizando errores explicitos sin fallback silencioso ante presets inexistentes.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Documentacion previa (`PLAN`, `DOC`, `ADR 0238`, `UC-223`) conforme a `AGENTS.md`.
  - Inclusion de `native/engine/third_party/tsf.h` (MIT), `assets/soundfonts/TimGM6mb.sf2` (GPL-2.0) y `assets/soundfonts/LICENSE_TimGM6mb.txt`.
  - Registro de `assets/soundfonts/` en `pubspec.yaml`.
  - Pruebas TDD en `test/features/audio_synthesizer/a2_us_4_4_tinysoundfont_gm_test.dart`.
  - Modulo C11 `native/engine/tunner_sf2_synth.h` y `native/engine/tunner_sf2_synth.c`, integrado en `hook/build.dart` y `native/engine/CMakeLists.txt`.
  - Wrapper Dart FFI `lib/features/audio_synthesizer/data/tiny_soundfont_ffi.dart`.
  - Integracion limpia en `SoundFontSynthesizerService` y `AudioSynthesizerService` (`IAudioSynthesizerService`) cuando se solicite un banco SF2 real.
- **Excluido (Out-of-Scope):**
  - Eliminacion del banco procedural `TunnerAcousticSoundFontBank` (sigue disponible como respaldo ligero en Pure Dart para pruebas unitarias y entornos sin native assets).
  - Retiro total de `audioplayers` en pantallas de presentacion (cubierto por historia posterior de Fase 4).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5` (`dart:ffi`, `package:ffi: ^2.1.3`).
  - Flutter SDK: `3.41.9` (`stable`).
  - Native Assets: `hooks: ^2.0.2`, `code_assets: ^1.2.1`, `native_toolchain_c: ^0.19.2`.
  - Sintetizador SF2: `TinySoundFont` (`tsf.h` v0.9, licencia MIT).
  - Banco General MIDI: `TimGM6mb.sf2` (Tim Brecht / MuseScore, licencia GPL-2.0).
- **Riesgo Tecnologico:**
  - Compilacion de `tsf.h` bajo flags estrictos `-std=c11 -Wall -Wextra` en `gcc` y `clang`: se aislara en `tunner_sf2_synth.c` controlando advertencias de terceros si existieran sin ocultar advertencias del codigo propio.
  - Tamano del asset `TimGM6mb.sf2` (~5.7 MiB): registrado bajo `assets/soundfonts/` en `pubspec.yaml` y cargado perezosamente solo cuando se solicita.
  - Seguridad en hilos de audio: preasignacion de voces (`tsf_set_max_voices`) y cola SPSC lock-free `<stdatomic.h>` para eventos de notas cuando se conecta al grafo *pull* de `TunnerAudioEngine`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Previa y Preparacion de Assets
- [x] Lectura de `AGENTS.md`, `plantilla_documentacion.md` y `plantilla_plan_implementacion.md`.
- [x] Crear `PLAN_A2_US_4_4_tinysoundfont_gm_bank.md`, `DOC_A2_US_4_4_tinysoundfont_gm_bank.md`, `0238_tinysoundfont_and_gm_soundfont_bank.md` y `223_uc_tinysoundfont_gm_bank.md`.
- [x] Copiar `tsf.h` a `native/engine/third_party/tsf.h` y `TimGM6mb.sf2` a `assets/soundfonts/TimGM6mb.sf2`.
- [x] Crear `assets/soundfonts/LICENSE_TimGM6mb.txt` y registrar `assets/soundfonts/` en `pubspec.yaml`.

### Paso 2: Pruebas TDD Iniciales
- [x] Escribir `test/features/audio_synthesizer/a2_us_4_4_tinysoundfont_gm_test.dart` cubriendo carga real de `TimGM6mb.sf2`, 128 programas GM + banco 128, renderizado estereo de piano/cuerdas/vientos/percusión y error explicito ante preset inexistente en C y Dart.

### Paso 3: Capa Nativa C11 (`native/engine/`)
- [x] Crear `native/engine/tunner_sf2_synth.h` y `native/engine/tunner_sf2_synth.c`.
- [x] Actualizar `hook/build.dart` y `native/engine/CMakeLists.txt` para compilar `tunner_sf2_synth.c` dentro de `tunner_audio_engine`.
- [x] Validar compilacion C11 con `gcc` y `clang`.

### Paso 4: Capa Dart FFI e Integracion de Servicios (`lib/features/audio_synthesizer/data/`)
- [x] Implementar `lib/features/audio_synthesizer/data/tiny_soundfont_ffi.dart`.
- [x] Integrar soporte SF2 real en `SoundFontSynthesizerService` y `AudioSynthesizerService` (`IAudioSynthesizerService`) preservando pureza de dominio (`ARCH-1`).

### Paso 5: Verificacion, Formato y Commit
- [x] Ejecutar `dart format`, `flutter analyze` y `flutter test test/features/audio_synthesizer/`.
- [x] Verificar pruebas de arquitectura (`test/core/architecture/`).
- [ ] Realizar commit limpio en `audit2/p4/us-4-4-tinysoundfont-y-banco-gm-con-instrumentos` sin abrir PR.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/audit2/p4/us-4-2-motor-de-audio-miniaudio-con-grafo` (`6bb7bdf`).
- **Mitigacion Inmediata:** Eliminar `native/engine/tunner_sf2_synth.*`, `native/engine/third_party/tsf.h`, `assets/soundfonts/`, `lib/features/audio_synthesizer/data/tiny_soundfont_ffi.dart` y revertir las entradas en `hook/build.dart`, `native/engine/CMakeLists.txt`, `pubspec.yaml` y servicios de audio.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo y documentacion libres de emojis, adheridos a [AGENTS.md](../../AGENTS.md).
- [ ] Compilacion C11 exitosa en `gcc` y `clang`.
- [ ] Carga real de `TimGM6mb.sf2`, verificacion de 128 programas GM + banco 128 y renderizado estereo no nulo.
- [ ] Error explicito en C y Dart ante preset inexistente sin fallback silencioso.
- [ ] `dart format`, `flutter analyze` y `flutter test test/features/audio_synthesizer/` pasando al 100%.
