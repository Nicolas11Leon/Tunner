# Caso de Uso 266: Hub Unificado de 10 Estudios Simulables Clase GarageBand y EnsembleStudiosMcpModule

## 1. Descripción General
Expande el ecosistema de estudios interactivos simulables de Tunner de 4 instrumentos base (*Guitar*, *Piano*, *Bass*, *Drums*) a **10 estudios simulables** mediante 6 nuevos motores en `EnsembleInstrumentStudioEngine` (*Smart Strings*, *Brass Section*, *Woodwind Solo*, *Analog Synth Pad*, *World Plucked*, *Latin Percussion*), integrados en el hub unificado `GarageBandMultiInstrumentHubWidget` y expuestos vía `EnsembleStudiosMcpModule` (`expectedModuleCount = 23`).

## 2. Actores
- **Estudiante / Compositor:** Selecciona cualquiera de los 10 estudios, ajusta articulación (`EnsembleArticulation`), dispara acordes/patrones con síntesis PCM offline y exporta la progresión a `MeasureEntity`.
- **Cliente MCP / Agente IA:** Consulta `tunner://ensemble_studios/catalog` y ejecuta `ensemble_studios.list_instruments`, `ensemble_studios.play_to_score` y `ensemble_studios.synthesize_wav`.

## 3. Precondiciones
- Síntesis 100% offline en Dart puro dentro de `lib/features/instrument/domain/` sin dependencias de UI ni `dart:io` (`ARCH-09`) y sin ciclos SCC (`ARCH-07`).
- `GarageBandMultiInstrumentHubWidget` utiliza exclusivamente tokens de `StudioThemeScope.tokensOf(context)` y `StudioIcon` (`US-9`).

## 4. Diagrama de Casos de Uso
```mermaid
flowchart LR
  User((Músico / MCP)) --> UC1[Seleccionar Estudio en Hub 10-en-1]
  User --> UC2[Sintetizar Acorde / Articulación PCM Offline]
  User --> UC3[Exportar Progresión a MeasureEntity]
  User --> UC4[Invocar EnsembleStudiosMcpModule]
```

## 5. Diagrama de Secuencia
```mermaid
sequenceDiagram
  participant UI as GarageBandMultiInstrumentHubWidget
  participant Engine as EnsembleInstrumentStudioEngine
  participant MCP as EnsembleStudiosMcpModule

  UI->>Engine: synthesizeChordPcm(instrument, chord, articulation)
  Engine-->>UI: Float32List PCM
  UI->>Engine: progressionToMeasures(instrument, chords, articulation)
  Engine-->>UI: List<MeasureEntity>
  MCP->>Engine: catalog / play_to_score / synthesize_wav
```

## 6. Flujo Principal y Postcondiciones
1. **Selección en el Hub:** `GarageBandMultiInstrumentHubWidget` permite alternar entre los 4 estudios dedicados y los 6 estudios de `EnsembleInstrumentStudioWidget`.
2. **Síntesis y Exportación:** Cada toque sintetiza PCM real (`Float32List`) y construye `MeasureEntity` válido para el editor de partituras.
3. **Módulo MCP (`#23`):** `TunnerMcpBootstrap` registra `EnsembleStudiosMcpModule` (`expectedModuleCount = 23`).

## 7. Flujos Alternativos y de Error
- Si la progresión está vacía al pulsar *Export Score*, la acción no emite medidas vacías.
- Si se solicita un instrumento inexistente en MCP, retorna error estructurado sin fallbacks silenciosos.
