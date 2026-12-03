# Caso de Uso 228: Grabacion Real del Bus Maestro, Toma del Usuario y Mixdown del Vault

## Metadatos
- **ID:** `UC-228`
- **Historia:** `A2-US-4.9` (`#349`)
- **Fase:** Fase 4 / Core Audio, Practice Recorder, Audio Synthesizer & Media Vault
- **Estado:** Aprobado
- **Fecha:** `2026-12-02`
- **Autor:** Equipo de Arquitectura DSP y Motor Nativo Tunner

---

## 1. Descripcion
Este caso de uso formaliza la sustitucion completa de capturas vacias, omisiones de toma del usuario y marcadores artificiales en el pipeline de grabacion y mezcla de **Tunner**:
1. **REC Master real desde el bus maestro (`StudioMasterCaptureService` + `NativeAudioEngineFfi`):** Captura en tiempo real y determinista las tramas estereo finales del bus maestro (despues de mezcla de pistas, buses, ganancia maestra y limitador look-ahead) mediante un anillo SPSC lock-free en `libtunner_audio_engine`, volcadas en formato RIFF/WAVE canonico sin buffers vacios y reactivando el control `REC MASTER` en la consola maestra.
2. **Toma del usuario (`practice_recorder`) en exportacion y mixdown:** Lee y decodifica el archivo WAV real grabado por el usuario mediante `CanonicalWavCodec` / `OfflineWavDecoder`, lo remuestrea al `sampleRate` destino mediante `AudioResampler` y lo integra tanto en el stem `user_recorded_take.wav` como en el `master_mixdown.wav`.
3. **Mixdown del `media_vault` de grado estudio:** Remuestrea cada pista de forma independiente desde su `sampleRate` nativo hasta la frecuencia de exportacion (interpolacion sinc enventanada o lineal), aplica recorte temporal por clip (`trimStartMs` / `trimEndMs`), renderiza clips MIDI/SMF con instrumentos reales (`OfflineScoreWavRenderer` / SoundFont / pool polifonico) y protege el bus final mediante limitacion look-ahead sin retardo de fase (`OfflineMasterLimiter`).

---

## 2. Diagrama de Caso de Uso

```mermaid
graph TD
    User([Musico / Productor]) --> UC_RecMaster[Grabar Bus Maestro en Vivo REC MASTER]
    User --> UC_ExportTake[Exportar Stems y Mixdown con Toma del Usuario]
    User --> UC_VaultMixdown[Exportar Mixdown Multitrack del Media Vault]

    subgraph Master Capture Pipeline
        UC_RecMaster --> NativeTap[NativeAudioEngineFfi Master Ring SPSC]
        NativeTap --> CaptureSvc[StudioMasterCaptureService]
        CaptureSvc --> WavOut1[WAV Maestro Canonico No Vacio]
    end

    subgraph Practice Take Export Pipeline
        UC_ExportTake --> TakeRead[Lectura WAV de Toma Activa]
        TakeRead --> WavDec[CanonicalWavCodec / OfflineWavDecoder]
        WavDec --> Resampler1[AudioResampler a SampleRate Destino]
        Resampler1 --> StemAndMaster[Mezcla en Master Mixdown y Stem Dedicado]
    end

    subgraph Media Vault Mixdown Pipeline
        UC_VaultMixdown --> ClipTrim[Recorte trimStartMs / trimEndMs]
        UC_VaultMixdown --> MidiSynth[Render MIDI SMF con Instrumentos Reales]
        ClipTrim --> Resampler2[Remuestreo Sinc / Lineal por Pista]
        MidiSynth --> Resampler2
        Resampler2 --> Limiter[OfflineMasterLimiter]
        Limiter --> WavOut2[Mixdown WAV Canonico Limitado]
    end
```

---

## 3. Diagrama de Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor User as Musico
    participant UI as MasterStripPanel / ExportModal
    participant Matrix as StudioAudioDeviceMatrixService
    participant Capture as StudioMasterCaptureService
    participant Engine as NativeAudioEngineFfi (C11)
    participant Synth as StemAudioSynthesizer
    participant Vault as TimelineMixdownIsolateHelper

    Note over UI,Engine: Flujo 1: Grabacion Real REC MASTER
    User->>UI: Pulsa REC MASTER
    UI->>Matrix: startMasterRecording(path)
    Matrix->>Capture: startCapture(destinationPath, sampleRate)
    Capture->>Engine: setMasterCaptureEnabled(true)
    loop Cada bloque de audio del grafo
        Engine->>Engine: Render tracks -> buses -> master limiter -> master_capture_ring
        Capture->>Engine: readMasterCapturePcm(left, right, maxFrames)
        Capture->>Capture: Escribir frames PCM16 en WAV
    end
    User->>UI: Detiene REC MASTER
    UI->>Matrix: stopMasterRecording()
    Matrix->>Capture: stopCapture()
    Capture->>Engine: setMasterCaptureEnabled(false) + drain restante
    Capture-->>UI: Archivo WAV maestro valido con audio real

    Note over User,Synth: Flujo 2: Toma del Usuario en Export/Mixdown
    User->>Synth: exportStemsAndMidi(includeRecordedTake: true, recordedPcmBytes)
    Synth->>Synth: OfflineWavDecoder.decode(wavBytes)
    Synth->>Synth: AudioResampler.resampleStereo(srcRate -> targetRate)
    Synth->>Synth: Mezclar toma en master_mixdown.wav + emitir stem_user_recorded_take.wav

    Note over User,Vault: Flujo 3: Mixdown Media Vault
    User->>Vault: renderWavMixdownAsync(project, assetsById, targetRate, soundFont)
    Vault->>Vault: Decodificar/obtener PCM o renderizar MIDI con instrumentos reales
    Vault->>Vault: Remuestrear por pista (sinc/lineal) y recortar (trimStartMs..trimEndMs)
    Vault->>Vault: Aplicar OfflineMasterLimiter y codificar WAV canonico
```

---

## 4. Precondiciones y Postcondiciones

### 4.1 Precondiciones
1. Para `REC MASTER` nativo, `NativeAudioEngineFfi` se encuentra inicializado y vinculado a `StudioMasterCaptureService` via `IMasterBusAudioTap`, o bien `StudioAudioDeviceMatrixService.processMasterStereoSamples` alimenta bloques estereo validos.
2. Para exportacion con toma del usuario, `PracticeRecordingEntity` referencia un archivo WAV legible o `recordedPcmBytes` validos decodificables por `CanonicalWavCodec` / `OfflineWavDecoder`.
3. Para mixdown del `media_vault`, `TimelineProjectEntity` contiene al menos una pista audible con clips cuyo `assetId` referencia audio PCM/WAV, MIDI SMF (`MThd`) o partitura parseable.

### 4.2 Postcondiciones
1. El WAV generado por `REC MASTER` supera `OfflineWavDecoder.validateStrict` y contiene todas las muestras reales renderizadas en el bus maestro (energia RMS > 0 cuando el grafo produce señal, cero buffers vacios).
2. `MasterStripPanel` habilita el boton `REC MASTER` / `GRABANDO` enlazado a `startMasterRecording` y `stopMasterRecording`, manteniendo las demas etiquetas veraces de `A2-US-2.4` cuyo motor de tiempo real aun no esta activo.
3. La toma del usuario aparece fielmente remuestreada tanto en su stem individual como mezclada en `master_mixdown.wav` al `sampleRate` destino.
4. El mixdown del `media_vault` respeta `trimStartMs`/`trimEndMs`, conserva tono y duracion ante tasas mixtas por pista mediante remuestreo sinc/lineal, sintetiza clips MIDI con instrumentos reales y mantiene todos los picos dentro del techo del limitador maestro sin distorsion por recorte duro.

---

## 5. Flujo Principal y Flujos Alternativos / de Error

### 5.1 Flujo Principal
1. **REC Master:** `StudioMasterCaptureService.startCapture` abre el archivo destino con cabecera WAV provisional, habilita el tap nativo `setMasterCaptureEnabled(true)` y drena bloques periodicamente (sin busy-waiting) hasta `stopCapture()`, que drena el remanente del anillo SPSC y reescribe la cabecera RIFF/WAVE final con `CanonicalWavCodec.buildHeader`.
2. **Toma del usuario:** `PracticeRecorderController` / `ScoreEditorController` leen los bytes WAV de `activeRecording.filePath`; `StemAudioSynthesizer` detecta la cabecera RIFF/WAVE, decodifica con `CanonicalWavCodec.decode`, remuestrea con `AudioResampler` al `config.sampleRate` y mezcla la toma en el master mixdown ademas de exportarla como stem estereo canonico.
3. **Vault Mixdown:** `TimelineMixdownIsolateHelper` recopila PCM, tasas de muestreo y bytes MIDI/partitura de clips audibles; para cada pista remuestrea al `sampleRate` destino (sinc enventanada por defecto o lineal), recorta el intervalo `[trimStartMs, trimEndMs]`, sintetiza secuencias MIDI SMF con sus cambios de programa GM, banco (`0` o `128` de percusion) y paneo usando `OfflineScoreWavRenderer`, procesa la mezcla sumada con `OfflineMasterLimiter` y codifica el WAV final con `CanonicalWavCodec`.

### 5.2 Flujos Alternativos y de Error
- **FA-01 (Toma del usuario en PCM crudo heredado sin cabecera RIFF):** Si `recordedPcmBytes` no contiene cabecera RIFF/WAVE (compatibilidad heredada), se interpreta como PCM16 mono firmado little-endian normalizado y se empaqueta de forma segura sin fallar.
- **FA-02 (Clip sin PCM ni bytes MIDI/partitura):** Si un clip referencia un identificador sin datos binarios ni PCM disponibles, se emite el clic de marcador documentado de 50 ms a 440 Hz (`DOC-PERF-2026-107`).
- **FE-01 (Archivo WAV de toma corrupto o inexistente):** Se registra advertencia estructurada via `IStudioLogger` sin abortar la exportacion de las pistas restantes de la partitura.
- **FE-02 (Desbordamiento en anillo nativo):** El contador atomico `master_capture_overruns` contabiliza tramas descartadas en C sin bloquear ni asignar memoria en el hilo de audio.
