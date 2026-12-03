# Caso de Uso 112: Suite de 10 Estudios Simulables Estilo GarageBand (Superando los 8 Touch Instruments)

**ID:** `UC-112-TEN-SIMULABLE-GARAGEBAND-STUDIOS`  
**Estado:** Aprobado  
**Fecha:** 2026-12-03  
**Modulo:** `lib/features/instrument/`, `lib/mcp/modules/`

---

## 1. Resumen Ejecutivo

GarageBand ofrece 8 categorias base de Touch Instruments (Keyboard, Guitar, Bass, Drums, Strings, World, Alchemy Synth, Sampler). Para llevar Tunner al siguiente nivel y superar esa cobertura de forma 100% offline y verificable, se incorporan **6 nuevos estudios simulables** sobre un motor parametrico unificado (`EnsembleInstrumentStudioEngine`), alcanzando **10 estudios interactivos completos**:

1. **Guitar (`guitar`)** — Existente (`UC-103`)
2. **Smart Piano (`piano`)** — Existente (`UC-110`)
3. **Smart Bass (`bass`)** — Existente (`UC-110`)
4. **Beat Sequencer Drums (`drums`)** — Existente (`UC-110`)
5. **Smart Strings (`strings`)** — Violin, Viola, Chelo, Contrabajo (ataque de arco suave + vibrato + Grand Staff)
6. **Brass Section (`brass`)** — Trompeta, Trompa, Trombon, Tuba (transiente brillante + armonicos impares/pares)
7. **Woodwind Solo (`woodwinds`)** — Flauta, Clarinete, Saxofon Alto (soplo suave + parciales de tubo abierto/cerrado)
8. **Analog Synth Pad (`synth_pad`)** — Lead/Pad polifonico con desafinacion stereo/chorus y filtro envolvente
9. **World Plucked (`world_plucked`)** — Charango, Ukulele, Koto (escala pentatonica/andina + decaimiento brillante)
10. **Latin Percussion (`latin_percussion`)** — Congas, Bongos, Timbales, Cajon, Clave (sintesis modal de parches y madera)

---

## 2. Diagrama de Casos de Uso

```mermaid
flowchart LR
  User["Musico / Productor"]
  Agent["Agente IA (MCP)"]

  subgraph Hub["GarageBandMultiInstrumentHub (10 Estudios)"]
    Core["4 Estudios Base (Guitar, Piano, Bass, Drums)"]
    Ext["6 Estudios Nuevos (Strings, Brass, Woodwinds, Synth, World, Latin)"]
  end

  User --> Core
  User --> Ext
  Agent --> Ext
```

---

## 3. Diagrama de Secuencia

```mermaid
sequenceDiagram
  participant UI as GarageBandMultiInstrumentHubWidget
  participant Engine as EnsembleInstrumentStudioEngine
  participant Score as MeasureEntity[]

  UI->>Engine: Selecciona estudio (strings/brass/woodwinds/synth_pad/world_plucked/latin_percussion)
  UI->>Engine: synthesizePresetPcm(instrument, chord/note, articulation)
  Engine-->>UI: Float32List PCM + WAV PCM16
  UI->>Engine: progressionToMeasures(instrument, chords, articulation)
  Engine-->>Score: Lista de MeasureEntity validos (isValidMeasure == true)
```

---

## 4. Precondiciones y Postcondiciones

- **Precondiciones:** Todo procesamiento DSP y generacion de partituras ocurre localmente en Pure Dart.
- **Postcondiciones:** Cada uno de los 10 estudios genera audio no silencioso (`RMS > 0.02`) y compases validos (`MeasureEntity.isValidMeasure == true`).
