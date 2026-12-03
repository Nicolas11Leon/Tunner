# Caso de Uso 249: Cuantizacion por Onsets Absolutos sobre PPQ 960 con Tresillos

- **ID:** `UC-249`
- **Historia Relacionada:** `A2-US-7.2 (#369) [S1]` (`DSP-08`, `DSP-24`)
- **Estado:** `Aprobado`
- **Modulo:** `features/transcription`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Actor["Musico / Motor de Transcripcion"]
    UC1(["UC-249.1: Cuantizar onsets absolutos en PPQ 960 sin deriva"])
    UC2(["UC-249.2: Representar figuras largas > 16 semicorcheas con ligaduras"])
    UC3(["UC-249.3: Cuantizar subdivisiones en tresillos 320/160 ticks"])
    UC4(["UC-249.4: Asignar dt al estado previo en LiveTranscriptionEngine"])

    Actor --> UC1
    Actor --> UC2
    Actor --> UC3
    Actor --> UC4
    UC1 -.->|incluye| UC2
    UC1 -.->|extiende opcionalmente| UC3
```

---

## 2. Diagrama de Secuencia / Flujo

```mermaid
sequenceDiagram
    participant Audio as "Segmentos / Frames de Pitch"
    participant Pipeline as "UnifiedTranscriptionPipeline"
    participant Quantizer as "RhythmicQuantizer (PPQ 960)"
    participant Score as "HierarchicalScore (v2, PPQ=960)"

    Audio->>Pipeline: segments(startMs, endMs, noteName)
    loop Cada segmento en linea de tiempo
        Pipeline->>Quantizer: msToTicks(startMs, tempoMap) -> quantizeAbsoluteTick960(allowTriplets)
        Quantizer-->>Pipeline: qStart960
        Pipeline->>Quantizer: msToTicks(endMs, tempoMap) -> quantizeAbsoluteTick960(allowTriplets)
        Quantizer-->>Pipeline: qEnd960
        Pipeline->>Pipeline: Emitir silencio si qStart960 > cursor960
        Pipeline->>Quantizer: decomposeDuration960(qEnd960 - cursor960)
        Quantizer-->>Pipeline: Lista de figuras canonicas (ligadas si > 1 figura o cruza compas)
        Pipeline->>Score: MeasureEntity(ticksPerQuarter: 960, isTiedToNext/tiedFromPrevious)
    end
```

---

## 3. Especificacion del Caso de Uso

### 3.1 Actores
- **Primario:** Motor de transcripcion offline (`UnifiedTranscriptionPipeline`, `AudioToScoreTranscriptionEngine`) y en tiempo real (`LiveTranscriptionEngine`).
- **Secundario:** Usuario final (musico) que graba o importa audio para obtener una partitura `HierarchicalScore`.

### 3.2 Precondiciones
1. Se dispone de segmentos acústicos con marcas temporales absolutas (`startMs`, `endMs`) o frames en tiempo real con `timestampMs` / `clockMsProvider`.
2. Existe un `TempoMap` o `bpm` valido en el rango `[20, 320]` y una `TimeSignature` valida.

### 3.3 Postcondiciones
1. Cada nota y silencio se proyecta sobre la rejilla canonica `PPQ = 960` sin deriva acumulada entre compases.
2. Las duraciones mayores a una redonda (`> 3840` ticks en 4/4) o no representables por una sola figura canonica se descomponen en figuras ligadas (`isTiedToNext` / `tiedFromPrevious`) dentro del compas y a traves de la barra de compas.
3. Si `allowTriplets == true`, la rejilla incluye tresillos de corchea (`320` ticks) y tresillos de semicorchea (`160` ticks).
4. En `LiveTranscriptionEngine`, cada `dtMs` calculado por diferencia de timestamps se acredita al estado previo antes de procesar el cambio de estado o silencio.

### 3.4 Flujo Principal
1. El pipeline convierte `startMs` y `endMs` de cada segmento a ticks continuos `PPQ = 960` mediante `msToTicks(ms, tempoMap)`.
2. `RhythmicQuantizer.quantizeAbsoluteTick960` ajusta cada instante absoluto al punto de rejilla mas cercano (binario `120/240/...` o con tresillos `160/320/640/800` si `allowTriplets` esta activo).
3. El cursor temporal global avanza de `qStart960` a `qEnd960`, insertando silencios exactos en cualquier brecha `qStart960 > cursor960`.
4. Cada duracion se parte en los limites de compas (`totalTicksForPpq(960)`) y, dentro de cada compas, en figuras canonicas encadenadas mediante `isTied` (`isTiedToNext`) y `tieStop` (`tiedFromPrevious`).

### 3.5 Flujos Alternativos y de Error
- **A1 (Duracion colapsada `qEnd960 <= qStart960`):** Para notas audibles validas (`>= minNoteDurationMs`), se asigna el paso minimo de rejilla (`160` con tresillos o `120` binario) para no descartar notas rapidas legibles.
- **A2 (Tresillos desactivados):** Si `allowTriplets == false`, ningun tick se cuantiza a `160`, `320`, `640` ni `800`.
- **A3 (Modo legacy v1 en `LiveTranscriptionEngine` / `VocalScoreConverter`):** Si el paquete base opera en `ticksPerQuarter = 4`, la cuantizacion se mantiene compatible escalando desde PPQ 960 y dividiendo duraciones mayores a `16` semicorcheas con ligaduras.
- **E1 (Buffer vacio o silencio absoluto):** Se retorna un compas unico lleno con silencio de duracion `totalTicksForPpq(ticksPerQuarter)`.
