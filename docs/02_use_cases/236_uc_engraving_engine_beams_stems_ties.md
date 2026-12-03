# Caso de Uso 236: Motor de Grabado Musical (Alteraciones, Figuras, Barras, Plicas, Ligaduras y Voces)

- **ID:** `UC-236`
- **Historia Relacionada:** `A2-US-5.7` (`#356`)
- **Actor Principal:** Motor de Grabado y Partitura (`RealSheetMusicPainter` / `MeasureAccidentalResolver` / `EngravingRules`)
- **Actores Secundarios:** `SmuflGlyphPathEngine`, `SmuflFontMetadata`, `TimeSignature`, `SpelledPitch`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Usuario["Musico / Compositor / Estudiante"]
    Painter["RealSheetMusicPainter"]

    subgraph Grabado["Motor de Grabado Musical (A2-US-5.7)"]
        UC1(("UC-236.1: Resolver Alteraciones por Armadura y Compas"))
        UC2(("UC-236.2: Mapear Figuras y Puntillos Simples/Dobles"))
        UC3(("UC-236.3: Agrupar Barras por Metrica y Extender Plicas"))
        UC4(("UC-236.4: Conectar Ligaduras Intra e Inter-Compas"))
        UC5(("UC-236.5: Unificar Plicas, Voces y Desplazar Segundas"))
    end

    Usuario --> Painter
    Painter --> UC1
    Painter --> UC2
    Painter --> UC3
    Painter --> UC4
    Painter --> UC5
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Caller as Workspace / Widget
    participant Painter as RealSheetMusicPainter
    participant Acc as MeasureAccidentalResolver
    participant Rules as EngravingRules
    participant Engine as SmuflGlyphPathEngine
    participant Canvas as Flutter Canvas

    Caller->>Painter: paint(canvas, size)
    Painter->>Painter: computeEngravingLayout(size)
    Painter->>Acc: resolveMeasureAccidentals(notes, keySignatureFifths)
    Acc-->>Painter: Alteraciones visibles (con becuadros, sin redundantes)
    Painter->>Rules: resolveFigures(notes, ticksPerQuarter)
    Painter->>Rules: planVoicesAndChords(notes, clef)
    Rules-->>Painter: Columnas de acordes, direccion de plica y dx de segundas
    Painter->>Rules: planBeamGroups(columns, timeSignature, ticksPerQuarter)
    Rules-->>Painter: Grupos metricos (6/8 x3, 4/4 por pulso) y sub-barras
    Painter->>Painter: Calcular recta de barra y tipY exacto para cada plica
    Painter->>Rules: resolveTies(notes, previousMeasureNotes, nextMeasureNotes)
    Painter->>Engine: drawAccidental / drawNotehead / drawAugmentationDot / drawRest
    Painter->>Engine: drawStemSegment / drawFlag
    Painter->>Canvas: Trazar barras primarias/secundarias y arcos de ligadura
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- El compas contiene una `TimeSignature` valida, `keySignatureFifths` en `[-7..7]`, `clef` valida y una lista de `HierarchicalNote` ordenadas o desordenadas con `voice >= 1` y `staff >= 1`.
- El `Canvas` receptor posee dimensiones finitas y estrictamente positivas (`width > 0`, `height > 0`).

### Postcondiciones
- Las alteraciones reflejan el estado real respecto a la armadura y notas previas de la misma `(staff, step, octave)` en el compas, emitiendo becuadros ante cancelaciones y suprimiendo repeticiones o alteraciones ya implicadas por la armadura o por ligaduras entrantes.
- Todas las figuras desde redonda hasta semifusa (incluyendo corchea con puntillo y doble puntillo) muestran la cabeza, puntillos y banderillas/barras correctas.
- Los grupos de barras obedecen la subdivision metrica (`6/8` de 3 en 3 corcheas, `4/4` y `3/4` por pulso, compases aditivos por sus grupos), y todas las plicas del grupo finalizan exactamente sobre la recta de la barra.
- Las ligaduras conectan exclusivamente notas sucesivas de igual `(staff, voice, pitch)` dentro del compas o cruzando la barra de compas.
- En polifonia, `voice == 1` dirige plicas hacia arriba y `voice == 2` hacia abajo; los acordes comparten una plica unica con desplazamiento lateral en intervalos de segunda.

---

## 4. Flujo Principal

1. `RealSheetMusicPainter` invoca `computeEngravingLayout(size)` para obtener un `EngravedMeasureLayout` inmutable y determinista.
2. `MeasureAccidentalResolver` ordena cronologicamente las notas por `(startTick, staff, voice)` y calcula las alteraciones visibles manteniendo un mapa por `(staff, step, octave)` inicializado con `keySignatureFifths`.
3. `EngravingRhythmicFigure` clasifica cada duracion (legacy `1/16` o `PPQ = 960`) obteniendo `notehead`, `dots` (`0..2`), `flagCount` y `beamCount`.
4. `VoiceAndChordPlanner` agrupa notas simultaneas por `(startTick, staff, voice)`, determina direccion de plica por voz o extremos diatonicos, y calcula desplazamiento horizontal de segundas y columnas de alteraciones.
5. `BeamGroupPlanner` agrupa columnas beamables consecutivas dentro del mismo `(staff, voice)` y dentro del mismo pulso metrico de `TimeSignature.beatDurationsInTicks`. Para cada grupo se calcula la pendiente acotada de la barra y la coordenada `stemTipY` exacta de cada columna en la recta de la barra.
6. `TieConnectionPlan` resuelve arcos intra-compas e inter-compas (`previousMeasureNotes` / `nextMeasureNotes`) orientados segun la direccion de plica o voz.
7. `_paintStaticScore` dibuja pentagrama, clave, armadura, metrica, alteraciones, cabezas, puntillos, plicas unificadas, banderillas o barras, silencios y arcos de ligadura sobre el `Canvas` cacheado.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Ligadura inter-compas):** Si una nota con `isTied == true` no tiene nota receptora en el compas actual, `TieConnectionPlan` traza el arco saliente hasta la barra final del compas; si `previousMeasureNotes` tiene una nota saliente ligada de igual `(staff, voice, pitch)`, el compas receptor dibuja el arco entrante hasta la cabeza inicial y suprime la alteracion redundante en esa nota receptora.
- **FA-02 (Corchea con puntillo seguida de semicorchea):** El grupo comparte 1 barra primaria entre ambas notas y la semicorchea recibe una barra secundaria parcial apuntando hacia la corchea con puntillo.
- **FA-03 (Tamano de canvas degenerado o lista vacia):** `computeEngravingLayout` retorna un layout vacio sin lanzar excepciones y `paint()` omite el trazado de notas.
