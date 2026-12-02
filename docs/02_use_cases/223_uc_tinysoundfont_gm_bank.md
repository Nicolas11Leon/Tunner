# Caso de Uso 223: Sintesis SoundFont SF2 Nativa con TinySoundFont y Banco General MIDI

- **ID:** `UC-223`
- **Historia Relacionada:** `A2-US-4.4` (`#344`)
- **Actor Principal:** Sistema de Sintesis de Audio / Secuenciador / Estudio Musical de Tunner
- **Actores Secundarios:** Wrapper `TinySoundFontFfi` (Dart), Motor Nativo `tunner_sf2_synth` (`tsf.h` en C11), Motor de Audio `TunnerAudioEngine` (`miniaudio`)

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Studio["Controlador / Servicio SoundFont (Dart)"]
    Engine["TunnerAudioEngine (Grafo Pull C11)"]
    Asset["Banco GM: assets/soundfonts/TimGM6mb.sf2"]

    subgraph Synth["tunner_sf2_synth + TinySoundFont (C11)"]
        UC1(("UC-223.1: Cargar Banco SF2 en Memoria/Archivo"))
        UC2(("UC-223.2: Consultar Catalogo GM (Banco 0 y 128)"))
        UC3(("UC-223.3: Validar Preset y Disparar NoteOn/NoteOff"))
        UC4(("UC-223.4: Renderizar Audio Estereo SF2 2.04"))
        UC5(("UC-223.5: Conectar como Fuente Pull a Pista"))
    end

    Studio --> UC1
    Asset --> UC1
    Studio --> UC2
    Studio --> UC3
    Studio --> UC4
    Studio --> UC5
    Engine --> UC5
    UC5 --> UC4
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Service as SoundFontSynthesizerService (Dart)
    participant FFI as TinySoundFontFfi (dart:ffi)
    participant CWrap as tunner_sf2_synth (C11)
    participant TSF as TinySoundFont (tsf.h)
    participant AudioGraph as TunnerAudioEngine (miniaudio)

    Service->>FFI: loadFromFile("assets/soundfonts/TimGM6mb.sf2")
    FFI->>CWrap: tunner_sf2_create_from_file(path, 44100, 64)
    CWrap->>TSF: tsf_load_filename(path) + tsf_set_output + tsf_set_max_voices(64)
    TSF-->>CWrap: puntero tsf* valido
    CWrap-->>FFI: TunnerSf2Synth*
    Service->>FFI: listPresets()
    FFI-->>Service: 128 programas GM (banco 0) + percusión (banco 128)

    alt Preset valido (ej. Piano 0:0, Cuerdas 0:48, Percusion 128:0)
        Service->>FFI: noteOn(bank: 0, preset: 48, midiKey: 60, velocity: 0.8)
        FFI->>CWrap: tunner_sf2_note_on(synth, 0, 48, 60, 0.8)
        CWrap->>TSF: tsf_get_presetindex(f, 0, 48) >= 0 -> tsf_note_on(...)
        TSF-->>CWrap: 1 (voz iniciada con capas, filtro y LFO SF2 2.04)
        CWrap-->>FFI: TUNNER_SF2_OK (0)
        FFI->>CWrap: tunner_sf2_render_planar(synth, outL, outR, frames, 0)
        CWrap->>TSF: tsf_render_float(f, scratch, frames, 0)
        TSF-->>CWrap: muestras estereo float32
    else Preset inexistente (ej. bank: 0, preset: 999)
        Service->>FFI: noteOn(bank: 0, preset: 999, midiKey: 60, velocity: 0.8)
        FFI->>CWrap: tunner_sf2_note_on(synth, 0, 999, 60, 0.8)
        CWrap->>TSF: tsf_get_presetindex(f, 0, 999) == -1
        CWrap-->>FFI: TUNNER_SF2_ERR_PRESET_NOT_FOUND (-2)
        FFI-->>Service: lanza StateError / TinySoundFontException (sin fallback silencioso)
    end

    opt Modo Tiempo Real con Grafo Pull
        Service->>FFI: attachToEngineTrack(engine, trackIndex)
        FFI->>AudioGraph: tunner_engine_set_track_pull_callback(...)
        AudioGraph->>CWrap: tunner_sf2_pull_callback() en bloque de audio
    end
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- El binario nativo `tunner_audio_engine` fue compilado con `tunner_sf2_synth.c` y `third_party/tsf.h` via Native Assets (`hook/build.dart`).
- El archivo `assets/soundfonts/TimGM6mb.sf2` (o un archivo `.sf2` valido provisto por el usuario) es accesible en disco o en memoria como `Uint8List`.
- La frecuencia de muestreo (`sampleRate`) es positiva (ej. 44100 Hz o 48000 Hz).

### Postcondiciones
- El SoundFont queda cargado una sola vez en memoria nativa con un limite preasignado de voces simultaneas (`tsf_set_max_voices`).
- Las notas disparadas sobre presets validos producen audio estereo (canales izquierdo y derecho) no nulo aplicando capas, generadores, filtros, envolventes y defaults SF2 2.04.
- Cualquier intento de seleccionar o disparar un `(bank, preset)` inexistente falla de forma explicita en C (`TUNNER_SF2_ERR_PRESET_NOT_FOUND`) y en Dart mediante excepcion, sin sustitucion silenciosa.

---

## 4. Flujo Principal

1. El consumidor (`SoundFontSynthesizerService` o `TinySoundFontFfi`) solicita cargar `assets/soundfonts/TimGM6mb.sf2` desde ruta absoluta/validada o desde bytes en memoria.
2. `tunner_sf2_create_from_file` (o `tunner_sf2_create_from_memory`) decodifica el SoundFont con `tsf_load_filename` / `tsf_load_memory`, configura la salida estereo `TSF_STEREO_INTERLEAVED` a `sampleRate` y preasigna las voces con `tsf_set_max_voices`.
3. Dart consulta el catalogo de presets (`tunner_sf2_get_preset_count` y `tunner_sf2_get_preset_info`) obteniendo los 128 programas GM en el banco 0 (`0..127`) y los kits de percusión en el banco 128.
4. Para sintetizar una nota o pasaje offline, Dart llama `noteOn(bank, preset, midiKey, velocity)`, renderiza bloques estereo (`renderPlanar` / `renderInterleaved` / `synthesizeNoteWav`), llama `noteOff(...)` y renderiza la cola de liberacion (*release*).
5. Para reproduccion en tiempo real dentro del grafo de audio, Dart enlaza la instancia al `TunnerAudioEngine` mediante `attachToEngineTrack` y encola notas via cola SPSC lock-free (`enqueueNoteOn` / `enqueueNoteOff`).

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Preset Inexistente):** Si `tsf_get_presetindex(f, bank, preset)` retorna `-1`, C retorna `TUNNER_SF2_ERR_PRESET_NOT_FOUND` (`-2`) sin disparar ninguna nota ni sustituir por preset 0; Dart lanza una excepcion explicita (`TinySoundFontPresetNotFoundException` / `ArgumentError`).
- **FA-02 (Archivo o Buffer SF2 Invalido):** Si la ruta no existe, esta vacia o los bytes no corresponden a un RIFF/sfbk valido, `tunner_sf2_create_*` retorna `NULL` y Dart lanza `StateError` / `ArgumentError` conservando intacto cualquier banco previo en `SoundFontSynthesizerService`.
- **FA-03 (Parametros MIDI Fuera de Rango):** Claves MIDI fuera de `[0, 127]` o velocidades fuera de `[0.0, 1.0]` (o `NaN`) son rechazadas con `TUNNER_SF2_ERR_INVALID_ARG` (`-1`) en C y `RangeError` / `ArgumentError` en Dart.
- **FA-04 (Agotamiento de Polifonia):** Si se supera `maxVoices`, TinySoundFont recicla la voz mas antigua o retorna fallo de asignacion de voz (`TUNNER_SF2_ERR_VOICE_ALLOC = -3`) sin provocar `malloc` en el callback de audio.
