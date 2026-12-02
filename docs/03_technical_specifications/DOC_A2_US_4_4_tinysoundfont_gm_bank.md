# Documentacion Tecnica: TinySoundFont y Banco GM con Instrumentos Reales (A2-US-4.4)

- **ID del Documento:** `DOC-AUDIO-2026-A2-US-4-4`
- **Titulo Oficial:** `Motor de Sintesis SoundFont 2.04 Nativo sobre TinySoundFont y Banco General MIDI TimGM6mb`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura DSP y Motor Nativo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la integracion del sintetizador **TinySoundFont** (`tsf.h` v0.9, licencia MIT) en la biblioteca nativa C11 `libtunner_audio_engine`, junto con la incorporacion del banco General MIDI completo `assets/soundfonts/TimGM6mb.sf2` (128 instrumentos melodicos y kits de percusión en banco 128, licencia GPL-2.0) y su enlace en Dart mediante `TinySoundFontFfi`. El objetivo es reemplazar las limitaciones del oscilador SF2 basico en Dart puro cuando se utiliza un archivo `.sf2` real, habilitando sintesis estereo completa conforme a SoundFont 2.04 (multiples capas de tecla/velocidad, muestras estereo enlazadas, filtro paso-bajo, LFOs, envolventes AHDSR y generadores heredados) tanto para renderizado offline a WAV como para ejecucion en tiempo real dentro del grafo *pull* de `miniaudio` (`A2-US-4.2`).

Adicionalmente, el diseno erradica los fallbacks silenciosos ante presets inexistentes: tanto la API nativa C (`TUNNER_SF2_ERR_PRESET_NOT_FOUND`) como `TinySoundFontFfi` y `SoundFontSynthesizerService` notifican errores explicitos cuando un par `(bank, preset)` solicitado no existe en el banco cargado.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Antes de esta historia (`A2-US-4.4`), la sintesis SF2 en Tunner presentaba las siguientes brechas detectadas en la auditoria forense v2:
1. `SYN-37` / `SYN-39`: El banco integrado (`TunnerAcousticSoundFontBank`) solo generaba 5 timbres procedurales, sin instrumentos reales General MIDI (piano acustico, cuerdas, vientos metal/madera, bateria GM).
2. `SYN-41` / `SYN-42`: `Sf2WavetableOscillator` en Dart procesaba una sola zona mono por nota, ignorando capas simultaneas (*preset/instrument layering*), enlaces estereo (`sampleLink`), filtros resonantes (`initialFilterFc`/`Q`), LFOs y valores por defecto SF2 2.04.
3. `SYN-46`: `Sf2SoundFont.findPreset` y `SoundFontSynthesizerService.synthesizeNoteWav` aplicaban un fallback silencioso al primer preset o a una onda senoidal cuando el preset no existia, enmascarando errores de programacion o partituras mal configuradas.

### 2.2 Fundamento Teorico / Fisico / Musical
TinySoundFont implementa el modelo de sintesis SoundFont 2.04:
1. **Conversion de Tono en Cents / Timecents:**
   La frecuencia de reproduccion respecto a la raiz `rootKey` y afinacion `coarseTune` / `fineTune` sigue la ley logaritmica de 1200 cents por octava:
   $$r_{\text{pitch}} = 2^{\frac{\Delta\text{cents}}{1200}} \cdot \frac{f_{s,\text{sample}}}{f_{s,\text{output}}}$$
2. **Envolventes AHDSR en Timecents y Centibels:**
   - Duraciones de fases (`delay`, `attack`, `hold`, `decay`, `release`) en *timecents* $tc$: $t = 2^{tc / 1200}\text{ s}$.
   - Atenuacion de sostenimiento y volumen en *centibels* ($1\text{ dB} = 10\text{ cB}$): $g = 10^{-cB / 200}$.
3. **Filtro Paso-Bajo Resonante Bi-Cuadratico:**
   Frecuencia de corte `initialFilterFc` en cents absolutos ($f_c = 8.176 \cdot 2^{fc / 1200}\text{ Hz}$) y factor de resonancia `initialFilterQ` en centibels.
4. **Paneo Estereo SF2:**
   Distribucion en rango $[-500, +500]$ decimas de porcentaje ($[-0.5, +0.5]$ normalizado) hacia canales izquierdo y derecho, respetando ademas enlaces estereo (`leftSample` / `rightSample`).
5. **Estandar General MIDI Level 1 (GM1):**
   - **Banco 0 (`0..127`):** 128 programas estandarizados (0: Acoustic Grand Piano, 40-48: Strings/Ensemble, 56-79: Brass & Reed/Pipe Winds, etc.).
   - **Banco 128:** Kits de percusión GM mapeados por numero de nota MIDI (ej. 36: Bass Drum 1, 38: Acoustic Snare, 42: Closed Hi-Hat).

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Carga de Banco SF2 Real):** Cargar `assets/soundfonts/TimGM6mb.sf2` desde archivo o memoria (`Uint8List`) usando `TinySoundFont` (`tsf_load_filename` / `tsf_load_memory`).
- **REQ-02 (Catalogo GM Completo):** Exponer y verificar la disponibilidad de los 128 programas GM (`bank = 0`, `preset = 0..127`) y del banco de percusión (`bank = 128`).
- **REQ-03 (Sintesis Estereo SF2 2.04):** Renderizar audio estereo no nulo (`float32` planar o intercalado, y WAV PCM de 16 bits estereo) para familias representativas: piano (`0:0`), cuerdas (`0:48` / `0:40`), vientos (`0:73` / `0:56`) y percusión (`128:0`), con energia en ambos canales y comportamiento diferenciado entre notas/velocidades.
- **REQ-04 (Error Explicito sin Fallback Silencioso):** Si `(bank, preset)` no existe en el SoundFont cargado, `tunner_sf2_*` retorna `TUNNER_SF2_ERR_PRESET_NOT_FOUND` (`-2`) y `TinySoundFontFfi` / `SoundFontSynthesizerService` (en modo SF2 real) lanzan una excepcion explicita (`TinySoundFontPresetNotFoundException`).
- **REQ-05 (Integracion con Motor Pull y Servicios Existentes):**
  - Permitir enlazar `TunnerSf2Synth` a cualquier pista (`0..15`) de `TunnerAudioEngine` via `tunner_engine_set_track_pull_callback` con cola SPSC lock-free de eventos MIDI para ejecucion sin `malloc` en el callback.
  - Integrar `TinySoundFontFfi` en `SoundFontSynthesizerService` y `AudioSynthesizerService` cuando se solicite un banco SF2 real, preservando compatibilidad total con el banco procedural esencial existente (`TunnerAcousticSoundFontBank`).
- **REQ-06 (Licenciamiento Transparente):** Documentar en `assets/soundfonts/LICENSE_TimGM6mb.txt` las licencias verificadas de `TimGM6mb.sf2` (GPL-2.0) y `tsf.h` (MIT), y registrar `assets/soundfonts/` en `pubspec.yaml`.

### 3.2 Casos de Borde y Condiciones de Error
- **Preset o banco inexistente:** Rechazo inmediato (`-2` en C, excepcion en Dart).
- **Ruta de archivo inexistente o buffer `.sf2` truncado:** `tunner_sf2_create_from_file` / `_from_memory` retorna `NULL`; Dart lanza `ArgumentError` / `StateError` sin corromper estado previo.
- **Nota MIDI o velocidad fuera de rango:** Claves fuera de `0..127` o velocidades fuera de `0.0..1.0` / `NaN` retornan `TUNNER_SF2_ERR_INVALID_ARG` (`-1`).
- **Cola SPSC de notas llena en modo pull real-time:** `tunner_sf2_enqueue_note_*` retorna codigo de cola llena (`-5`) incrementando contador atomico sin bloquear el hilo productor ni el callback de audio.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa Nativa C11 (`native/engine/`)
- `native/engine/third_party/tsf.h`: Cabecera single-header TinySoundFont v0.9 (MIT).
- `native/engine/tunner_sf2_synth.h`: API publica C11 exportada (`TUNNER_ENGINE_EXPORT`), codigos de error explicitos, lifecycle `create_from_file` / `create_from_memory` / `destroy`, inspeccion de presets, disparo directo (`note_on`/`note_off`), cola SPSC lock-free de notas (`enqueue_note_on`/`enqueue_note_off`), renderizado estereo (`render_interleaved`/`render_planar`) e integracion `attach_to_engine_track`.
- `native/engine/tunner_sf2_synth.c`: Implementa `#define TSF_IMPLEMENTATION` con `#include "third_party/tsf.h"`, buffer preasignado para renderizado planar sin asignaciones en runtime, cola SPSC basada en `<stdatomic.h>` y callback `TunnerTrackPullCallback`.
- Compilado dentro de la biblioteca compartida `tunner_audio_engine` en `hook/build.dart` y `native/engine/CMakeLists.txt`.

### 4.2 Capa de Infraestructura / Datos (`lib/features/audio_synthesizer/data/`)
- `tiny_soundfont_ffi.dart`: Wrapper `TinySoundFontFfi` usando `@DefaultAsset('package:tunner/features/audio_synthesizer/data/native_audio_engine_ffi.dart')` y soporte opcional de `customLibraryPath` absoluto validado (cumpliendo A2-US-0.8). Administra ciclo de vida con `dispose()` y `Finalizer`, conversion a `Float32List` estereo y codificacion WAV PCM estereo de 16 bits.
- `soundfont_synthesizer_service.dart`: Extiende `SoundFontSynthesizerService` para soportar modo nativo TinySoundFont (`loadNativeSoundFontFile`, `loadNativeSoundFontBytes`, `selectPreset(patch, bank: ...)` y `preferNativeTinySoundFont`) generando WAV estereo real via `TinySoundFontFfi` y validando presets sin fallback silencioso.
- `audio_synthesizer_service.dart`: Soporte opcional de `ISoundFontSynthesizerService` para reproducir notas con un banco SF2 real cuando se solicita (`playSoundFontNote` / delegacion opcional).

### 4.3 Capa de Dominio (`lib/features/audio_synthesizer/domain/`)
- Se mantienen puras las interfaces de dominio (`ISoundFontSynthesizerService`, `IAudioSynthesizerService`) sin dependencias de `dart:ffi` ni `dart:io`, respetando `ARCH-1`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia de Carga:** Carga unica del banco `TimGM6mb.sf2` (~5.7 MiB) en memoria nativa sin copia adicional en Dart cuando se carga desde archivo.
- **Consumo en Tiempo Real:** Preasignacion de voces mediante `tsf_set_max_voices` (por defecto 64 voces); cero llamadas a `malloc`/`free` dentro de `tunner_sf2_pull_callback` y `tunner_sf2_render_planar`.
- **Calidad Estereo:** Renderizado nativo en `float` de 32 bits a 2 canales (`L`/`R`), libre de saturacion temprana antes de la etapa Master del grafo.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] `test/features/audio_synthesizer/a2_us_4_4_tinysoundfont_gm_test.dart`:
  - Carga real de `assets/soundfonts/TimGM6mb.sf2` via `TinySoundFontFfi`.
  - Verificacion de los 128 presets GM (`bank: 0`, `preset: 0..127`) y del banco de percusión `128`.
  - Renderizado estereo no nulo para piano (`0:0`), cuerdas (`0:48`), vientos (`0:73` / `0:56`) y percusión (`128:0`).
  - Validacion de error explicito ante preset inexistente tanto en C como en Dart (`TinySoundFontPresetNotFoundException` / `-2`).
  - Integracion con `SoundFontSynthesizerService`, `IAudioSynthesizerService` y `TunnerAudioEngine` (`NativeAudioEngineFfi`).
- [x] Compilacion C11 exitosa con `gcc` y `clang` (`-std=c11 -Wall -Wextra`).
- [x] `dart format`, `flutter analyze --no-fatal-infos` y `flutter test test/features/audio_synthesizer/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *SoundFont Technical Specification 2.04*, Creative Technology Ltd. / E-mu Systems.
2. *TinySoundFont (tsf.h v0.9)*, Bernhard Schelling, MIT License.
3. *TimGM6mb.sf2 General MIDI SoundFont*, Tim Brecht / MuseScore, GNU GPL v2.0.
4. *General MIDI Level 1 Sound Set Specification*, MIDI Manufacturers Association (MMA).
