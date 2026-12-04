# Caso de Uso 110: Estudios Interactivos Multi-Instrumento (Piano, Bajo, Bateria) y MCPs Dedicados

**ID:** `UC-110-MULTI-INSTRUMENT-GARAGEBAND-MCPS`  
**Estado:** Aprobado  
**Fecha:** 2026-12-02  
**Modulo:** `lib/features/instrument/` y `lib/mcp/modules/`

---

## 1. Resumen Ejecutivo

Replicar el patron validado en `UC-103` (Guitar Studio + `GuitarMcpModule`) para dotar a Tunner de estudios interactivos estilo GarageBand y modulos MCP dedicados 100% offline para:
1. **Piano (`piano`):** Tiras de acordes Smart Piano con inversiones, octava base, patrones de acompanamiento (bloque, arpegio, Alberti, vals), sintesis aditiva de martillo y exportacion Grand Staff (`staff: 1` + `staff: 2`).
2. **Bajo (`bass`):** Tiras de bajo de 4 y 5 cuerdas (`standard4`, `dropD4`, `fiveString`), grooves (`rootEighths`, `octaveBounce`, `walkingQuarter`, `funkSyncopated`), sintesis calida de cuerda pulsada y exportacion en clave de Fa (`staff: 2`).
3. **Bateria (`drums`):** Kit sintetizado offline (Kick, Snare, Closed/Open Hi-Hat, Tom, Crash) con secuenciador de 16 pasos (semicorcheas), 5 grooves predefinidos y exportacion de partitura ritmica valida (`isValidMeasure == true`).

---

## 2. Actores y Precondiciones

- **Actores:** Musico / Estudiante, Agente IA via MCP (`piano.*`, `bass.*`, `drums.*`).
- **Precondiciones:**
  1. Los motores de dominio residen en `lib/features/instrument/domain/` en Pure Dart sin dependencias de Flutter UI ni red.
  2. Todos los modulos MCP se registran en `TunnerMcpBootstrap` sin colisionar con los 18 modulos existentes (`expectedModuleCount = 21`).

---

## 3. Diagrama de Casos de Uso

```mermaid
flowchart LR
  User["Musico / Estudiante"]
  Agent["Agente IA (MCP)"]

  subgraph Studios["Estudios GarageBand Offline"]
    UC1["Tocar Smart Piano + Inversiones"]
    UC2["Tocar Smart Bass + Grooves"]
    UC3["Programar Secuenciador de Bateria (16 pasos)"]
    UC4["Exportar Progresion a Partitura (MeasureEntity)"]
  end

  subgraph MCP["Modulos MCP por Instrumento"]
    M1["piano.* + tunner://piano/chords"]
    M2["bass.* + tunner://bass/grooves"]
    M3["drums.* + tunner://drums/kit"]
  end

  User --> UC1
  User --> UC2
  User --> UC3
  UC1 --> UC4
  UC2 --> UC4
  UC3 --> UC4

  Agent --> M1
  Agent --> M2
  Agent --> M3
```

---

## 4. Diagrama de Secuencia (Sincronizacion UI / MCP -> ScoreTree)

```mermaid
sequenceDiagram
  participant Caller as UI Widget o Cliente MCP
  participant Engine as Piano/Bass/Drums StudioEngine
  participant Score as MeasureEntity / HierarchicalScore

  Caller->>Engine: Selecciona acordes / groove / pasos (16 ticks)
  Engine->>Engine: Resuelve frecuencias MIDI o sintetiza PCM/WAV offline
  Caller->>Engine: progressionToMeasures / patternToMeasures
  Engine-->>Score: Lista de MeasureEntity (isValidMeasure == true)
  Engine-->>Caller: PCM Float32List / WAV bytes / MeasureEntity[]
```

---

## 5. Flujo Principal y Postcondiciones

1. El usuario o agente selecciona un instrumento (`piano`, `bass` o `drums`).
2. Dispara acordes, notas de bajo o pads/pasos de bateria con sintesis DSP determinista offline.
3. Exporta la progresion o patron ritmico a compases `MeasureEntity` validos (`occupiedTicks == totalTicks`).
4. **Postcondicion:** Toda audio-sintesis es verificable en amplitud RMS/pico y todo compas exportado cumple `MeasureEntity.isValidMeasure`.
