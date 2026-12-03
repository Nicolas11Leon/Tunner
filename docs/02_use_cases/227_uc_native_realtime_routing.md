# Caso de Uso 227: Enrutamiento Nativo en Tiempo Real sin audioplayers ni BytesSource

- **ID:** `UC-227`
- **Historia Relacionada:** `A2-US-4.7` (`#347`)
- **Actor Principal:** Sistema de Sintesis y Reproduccion en Tiempo Real (`AudioSynthesizerService`, `StudioCompositionRoot`)
- **Actores Secundarios:** `NativeAudioEngineFfi`, `NativeSequencerFfi`, `NativeStudioAudioEngine`, `TunerViewModel`, `MediaVaultViewModel`, `DjConsoleViewModel`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Tuner["TunerViewModel / ScoreEditor / Keyboard"]
    DJ["DjConsoleViewModel (SFX Pads)"]
    Vault["MediaVaultViewModel (Timeline / Preview)"]
    Flag["Feature Flag: useNativeAudioEngine"]

    subgraph NativeRouting["Ruta Nativa Real-Time (C11 miniaudio)"]
        UC1(("UC-227.1: Notas Polifonicas sin Colapso"))
        UC2(("UC-227.2: Click de Metronomo Inmediato"))
        UC3(("UC-227.3: Diapason Sine y Dron Loop en RAM"))
        UC4(("UC-227.4: SFX y Timeline sin Temp Files"))
        UC5(("UC-227.5: Fallback Seguro por Feature Flag"))
    end

    Tuner --> Flag
    DJ --> Flag
    Vault --> Flag
    Flag --> UC1
    Flag --> UC2
    Flag --> UC3
    Flag --> UC4
    Flag --> UC5
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Caller as ViewModel / Controlador
    participant Synth as AudioSynthesizerService
    participant Decoder as OfflineWavDecoder (RAM)
    participant Native as NativeAudioEngineFfi / NativeSequencerFfi
    participant Graph as Grafo Pull C11 (miniaudio)

    Caller->>Synth: playNoteTone / playMetronomeClick / startDiapasonTone / startDroneLoop / playPcmWav
    alt useNativeAudioEngine == true y binario nativo disponible
        alt Nota melodica (playNoteTone)
            Synth->>Native: triggerNoteTone(freqHz, durationMs, gain)
            Native->>Graph: Asignar voz libre en TUNNER_SOURCE_SYNTH_POLY (32 voces)
        else Clic metronomo (playMetronomeClick)
            Synth->>Native: triggerMetronomeClick(isDownbeat, gain)
            Native->>Graph: Disparar woodblock en TUNNER_SOURCE_METRONOME
        else Diapason (startDiapasonTone)
            Synth->>Native: setTrackSineSource(track=3, freqHz, gain, active=true)
            Native->>Graph: Generar seno continuo en TUNNER_SOURCE_SINE
        else Dron / SFX / Timeline / SoundFont (WAV en memoria)
            Synth->>Decoder: decode(wavBytes) en memoria RAM (cero archivos temporales)
            Synth->>Native: playPcmClip(samples, sampleRate, loop, category)
            Native->>Graph: Mezclar en slots PCM con interpolacion lineal
        end
    else useNativeAudioEngine == false o modo headless sin nativo
        Synth->>Caller: Fallback seguro a MemoryAudioSynthesizerService / StudioAudioEngine legacy
    end
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- La libreria nativa `libtunner_audio_engine` esta compilada via Native Assets o cargada mediante `customLibraryPath` valido.
- El parametro `useNativeAudioEngine` esta habilitado (`true` por defecto en produccion).

### Postcondiciones
- Todas las reproducciones de notas, metronomo, diapason, dron, SFX y timeline se procesan dentro del grafo nativo `miniaudio` sin invocar `audioplayers` ni `BytesSource`.
- No se crea ningun archivo temporal en `Directory.systemTemp` durante la reproduccion en tiempo real.
- Multiples llamadas simultaneas a `playNoteTone` o `playPcmWav` suenan simultaneamente en polifonia real sin truncar voces activas ni emitir completions espurios.

---

## 4. Flujo Principal

1. `StudioCompositionRoot.create()` inicializa `NativeAudioEngineFfi`, `NativeSequencerFfi` y `NativeStudioAudioEngine` cuando `useNativeAudioEngine` es `true` y `disablePlatformPlugins` es `false`.
2. `AudioSynthesizerService` recibe las instancias nativas (o las crea bajo demanda cuando `useNativeAudioEngine == true`).
3. Al recibir solicitudes de notas (`playNoteTone`), metronomo (`playMetronomeClick`), diapason (`startDiapasonTone`), dron (`startDroneLoop`) o buffers WAV de SoundFont/SFX/timeline (`playPcmWav`), `AudioSynthesizerService` traduce cada evento hacia el comando FFI o slot PCM en RAM correspondiente.
4. En cada bloque de audio (`miniaudio` duplex o `renderBlock`), el grafo pull mezcla todas las pistas (`Sequencer`, `Metronome`, `SynthPoly`, `Diapason`, `PcmClips`, `Drone`, `Timeline`) hacia los buses y el limitador Master.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Feature Flag Desactivado `useNativeAudioEngine = false`):** `AudioSynthesizerService` omite `NativeAudioEngineFfi` y utiliza el motor inyectado o `StudioAudioEngine` legacy (`MemoryStudioAudioEngine` si `disablePlatformPlugin == true`).
- **FA-02 (Binario Nativo No Disponible):** Si `NativeAudioEngineFfi.isNativeAvailable` resulta `false`, el servicio degrada de manera transparente al motor de respaldo sin lanzar excepciones.
- **FA-03 (Detencion Unificada de Timeline y Dron):** Al invocar `audioEngine.stopAll()` desde `MediaVaultViewModel` o `stopDroneLoop()`, los slots activos pasan a `STOPPING` con rampa de liberacion suave de 2 ms para evitar clics.
