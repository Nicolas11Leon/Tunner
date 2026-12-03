# Caso de Uso 225: Renderizado Offline Unificado con Stems Estereo por Parte Real

## Metadatos
- **ID:** `UC-225`
- **Historia:** `A2-US-4.6` (`#346`)
- **Fase:** Fase 4 / Audio Synthesizer & Exportacion
- **Estado:** Aprobado
- **Fecha:** `2026-12-02`
- **Autor:** Equipo de Arquitectura DSP y Motor Nativo Tunner

---

## 1. Descripcion
Este caso de uso formaliza el renderizado offline unificado de partituras multiparte (`FullSongScore`) y estudios (`HierarchicalScore`) hacia stems de audio estereo individuales, mixdown maestro estereo y exportacion MCP. El sistema instancia una sesion dedicada e isolada del mismo motor TinySoundFont o pool polifonico utilizado en vivo sin alterar el estado del pool vivo, sintetiza cada `Part` con su programa GM real, banco real (incluido banco 128 de percusion) y paneo estereo real, y codifica la salida mediante el codec WAV canonico unico (`CanonicalWavCodec` / `OfflineWavDecoder`) en 16-bit PCM, 24-bit PCM (con dither TPDF en cuantizacion entera) o 32-bit IEEE float.

---

## 2. Diagrama de Caso de Uso

```mermaid
graph TD
    User([Musico / Cliente MCP]) --> UC_RenderScore[Renderizar Partitura FullSongScore a WAV]
    User --> UC_ExportStems[Exportar Stems Estereo por Part y Mixdown]
    User --> UC_SelectFormat[Seleccionar Formato 16-bit / 24-bit / 32-bit Float]

    subgraph Offline Render Engine
        UC_RenderScore --> DedicatedPool[Crear Sesion Dedicada Aislada]
        UC_ExportStems --> DedicatedPool
        DedicatedPool --> PartLoop[Iterar Partes Reales del FullSongScore]
        PartLoop --> SynthEngine[TinySoundFontFfi / PolyphonicVoicePool Aislado]
        SynthEngine --> StereoPan[Aplicar Volumen y Paneo Estereo Real]
        StereoPan --> WavCodec[CanonicalWavCodec con Dither TPDF Entero]
        UC_SelectFormat --> WavCodec
    end

    subgraph Live Engine Boundary
        LivePool[Pool Vivo en Reproduccion] -. Estado Inmutable .-> DedicatedPool
    end
```

---

## 3. Diagrama de Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor Caller as Usuario / MCP SynthDroneMcpModule
    participant Synth as StemAudioSynthesizer / OfflineScoreWavRenderer
    participant LiveSF2 as SoundFontSynthesizerService (Vivo)
    participant IsoPool as IOfflineSynthPoolSession (Dedicada)
    participant Codec as CanonicalWavCodec

    Caller->>Synth: exportFullSongStemsAndMidi(score, format, soundFontService)
    Synth->>LiveSF2: createDedicatedOfflineSession(sampleRate)
    Note over LiveSF2: Crea nueva instancia nativa TinySoundFontFfi<br/>sin tocar voces activas ni sampleRate vivo
    LiveSF2-->>Synth: IsoPool (sesion dedicada)

    loop Para cada Part en score.parts (incl. pistas >= 3 y banco 128)
        Synth->>IsoPool: reset()
        Synth->>IsoPool: noteOn/noteOff con (part.effectiveBank, part.gmProgram)
        IsoPool-->>Synth: Buffer estereo planar (L, R)
        Synth->>Synth: Aplicar ganancia y paneo estereo real (cos/sin)
        Synth->>Codec: encodeStereo(left, right, format, enableTpdfDither)
        Note over Codec: 16/24-bit PCM aplica dither TPDF;<br/>32-bit IEEE float sin dither
        Codec-->>Synth: Stem WAV estereo (2 canales)
        Synth->>Synth: Acumular en Master Mixdown Estereo
    end

    Synth->>IsoPool: dispose()
    Synth->>Codec: encodeStereo(masterL, masterR, format)
    Codec-->>Synth: Master Mixdown WAV Estereo
    Synth-->>Caller: ExportBundleResult (stems estereo + master + MIDI)
```

---

## 4. Precondiciones y Postcondiciones

### 4.1 Precondiciones
1. Existe una partitura `FullSongScore` (con al menos una `Part`) o `HierarchicalScore` valida, y una configuracion `StemExportConfig` con `sampleRate > 0` y `WavSampleFormat` valido.
2. Si se utiliza sintesis SoundFont real, `SoundFontSynthesizerService` dispone de un banco cargado (por ejemplo `assets/soundfonts/TimGM6mb.sf2` o banco SF2 en memoria).

### 4.2 Postcondiciones
1. El pool o sintetizador vivo conserva exactamente sus voces activas (`activeVoiceCount`), frecuencia de muestreo, banco y preset previos sin interrupciones ni `panic()`.
2. Cada `Part` del `FullSongScore` produce un stem WAV estereo independiente (`channels == 2`) sintetizado con su programa GM real, banco real (incluyendo banco 128 de percusion) y paneo estereo real.
3. Todos los archivos WAV generados superan `OfflineWavDecoder.validateStrict` en su formato correspondiente (16-bit PCM, 24-bit PCM o 32-bit IEEE float).
4. La sesion dedicada offline ha sido liberada (`dispose()`).

---

## 5. Flujo Principal y Flujos Alternativos / de Error

### 5.1 Flujo Principal
1. El llamador (UI, servicio de aplicacion o modulo MCP `tunner_export_stems_and_midi` / `tunner_synth_score_wav`) solicita el renderizado especificando `FullSongScore`, `WavSampleFormat` y el servicio de sintesis activo.
2. `OfflineScoreWavRenderer` solicita una sesion dedicada aislada a `SoundFontSynthesizerService.createDedicatedOfflineSession` (o clona `PolyphonicVoicePool.cloneIsolated`).
3. Para cada `Part` en `score.parts`:
   a. Extrae eventos de nota con tiempos exactos PPQ 960 via `TempoMap`, aplicando transposicion solo en partes no percusivas.
   b. Dispara y renderiza los eventos en la sesion dedicada (`bank = part.effectiveBank`, `preset = part.gmProgram`).
   c. Aplica volumen y paneo estereo de potencia constante `part.pan` en `[-1.0, 1.0]`.
   d. Codifica el stem estereo mediante `CanonicalWavCodec.encodeStereo` (aplicando dither TPDF en 16/24-bit PCM).
   e. Acumula el stem en el bus maestro estereo.
4. Codifica el mixdown maestro estereo mediante `CanonicalWavCodec.encodeStereo` con limitacion suave `tanh` cuando corresponde.
5. Libera la sesion dedicada en bloque `finally` y retorna `ExportBundleResult`.

### 5.2 Flujos Alternativos y de Error
- **FA-01 (Partitura sin `SoundFontSynthesizerService` nativo):** Si no hay `.sf2` nativo cargado, el renderizador utiliza `PolyphonicVoicePool.cloneIsolated` o sintesis fallback estereo por parte (incluyendo sintesis percusiva atonal para `bank == 128`) respetando siempre eventos propios, volumen y paneo de cada `Part`.
- **FE-01 (Preset o banco inexistente en SF2 nativo):** Si una `Part` referencia un `(bank, gmProgram)` inexistente en el `.sf2` cargado, la sesion nativa lanza `TinySoundFontPresetNotFoundException` de forma explicita sin fallback silencioso, y el bloque `finally` libera la sesion dedicada.
- **FE-02 (Parametros invalidos en MCP):** Un `sampleFormat` desconocido o `scoreJson`/`fullScoreJson` mal formado genera `McpException.invalidParams` antes de iniciar el `Isolate`.
