# Caso de Uso 235: Renderizado Tipografico SMuFL con Fuente Bravura y Anclajes de Metadata

- **ID:** `UC-235`
- **Historia Relacionada:** `A2-US-5.6` (`#355`)
- **Actor Principal:** Motor de Partituras (`RealSheetMusicPainter` / `SmuflGlyphPathEngine`)
- **Actores Secundarios:** `BravuraFontLoader` (`AssetBundle`), `SmuflFontMetadata`, Flutter `Canvas` / `TextPainter`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Usuario["Musico / Estudiante"]
    Painter["RealSheetMusicPainter"]
    Bundle["AssetBundle (Bravura.otf + bravura_metadata.json)"]

    subgraph SMuFL["Motor Tipografico SMuFL (Bravura)"]
        UC1(("UC-235.1: Cargar Metadata y Fuente Bravura"))
        UC2(("UC-235.2: Resolver Codepoint SMuFL 1.4"))
        UC3(("UC-235.3: Calcular Anclajes y BBox desde Metadata"))
        UC4(("UC-235.4: Renderizar Glifo por Codepoint en Canvas"))
        UC5(("UC-235.5: Conectar Plica y Corchete por Anclaje"))
    end

    Usuario --> Painter
    Bundle --> UC1
    Painter --> UC2
    Painter --> UC3
    Painter --> UC4
    Painter --> UC5
    UC1 --> UC3
    UC2 --> UC4
    UC3 --> UC5
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant App as Arranque / Workspace
    participant Loader as BravuraFontLoader
    participant Meta as SmuflFontMetadata
    participant Painter as RealSheetMusicPainter
    participant Engine as SmuflGlyphPathEngine
    participant Canvas as Flutter Canvas

    App->>Loader: ensureLoaded(bundle)
    Loader->>Meta: SmuflFontMetadata.fromJsonString(bravura_metadata.json)
    Loader->>Meta: Actualizar SmuflMetadataRegistry.current
    Painter->>Engine: drawGClef / drawNotehead / drawRest / drawAccidental
    Engine->>Meta: bboxFor(glyphName) y stemUpAnchorFor / stemDownAnchorFor
    Engine->>Engine: Obtener o cachear TextPainter(codepoint, fontFamily: Bravura, fontSize: 4*sp)
    Engine->>Canvas: textPainter.paint(canvas, Offset(originX, originY - alphabeticBaseline))
    Painter->>Engine: drawStem(noteCenter, staffSpace, isUp)
    Engine->>Meta: stemUpSE / stemDownNW + engravingDefaults.stemThickness
    Engine->>Canvas: drawLine(stemStart, stemEnd)
    Painter->>Engine: drawFlag(stemTip, staffSpace, isUp, flagCount)
    Engine->>Meta: flagStemAnchorFor(flag8thUp/Down)
    Engine->>Canvas: textPainter.paint(canvas, flagOffset)
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- Los archivos `assets/fonts/Bravura.otf`, `assets/fonts/bravura_metadata.json` y `assets/fonts/OFL_Bravura.txt` estan incluidos en el paquete y registrados en `pubspec.yaml`.
- El parametro `staffSpace` es finito y mayor que cero.
- El `HierarchicalScore` / lista de `HierarchicalNote` contiene claves, duraciones y alteraciones validas.

### Postcondiciones
- Cada simbolo musical (clave de Sol `U+E050`, clave de Fa `U+E062`, clave de Do `U+E05C`, cabezas `U+E0A2`..`U+E0A4`, puntillo `U+E1E7`, corchetes `U+E240`..`U+E243`, alteraciones `U+E260`..`U+E264` y silencios `U+E4E3`..`U+E4E7`) se dibuja mediante el glifo SMuFL correspondiente en la fuente `Bravura`.
- Las plicas nacen exactamente en el punto `stemUpSE` (hacia arriba) o `stemDownNW` (hacia abajo) del glifo de cabeza de nota, sin espacios ni solapamientos incorrectos.
- Los corchetes se alinean al extremo de la plica usando `stemUpNW` o `stemDownSW`.

---

## 4. Flujo Principal

1. Al inicializar el modulo de partitura o al invocar `BravuraFontLoader.ensureLoaded()`, se parsea `assets/fonts/bravura_metadata.json` en `SmuflFontMetadata` y se registra en `SmuflMetadataRegistry`.
2. Durante el ciclo de pintura estatica de `RealSheetMusicPainter`, el painter consulta `engravingDefaults` para trazar pentagrama y barras con proporciones canonicas de Bravura.
3. Para la clave activa (`treble`, `bass`, `alto`, `tenor`, `treble8va`), `SmuflGlyphPathEngine` resuelve el codepoint SMuFL (`0xE050`, `0xE062`, `0xE05C`), calcula el desplazamiento horizontal usando `glyphBBoxes` y alinea la linea base alfabetica del `TextPainter` sobre la linea de referencia del pentagrama.
4. Para cada nota o silencio, el motor dibuja la alteracion, la cabeza de nota (`noteheadWhole`, `noteheadHalf`, `noteheadBlack`) o el silencio (`restWhole`..`rest16th`) usando `Bravura` a tamano $4.0 \times \text{staffSpace}$.
5. Para notas con plica, `drawStem` consulta `stemUpSE` o `stemDownNW` y `stemThickness` en `SmuflFontMetadata` y traza la plica desde el anclaje exacto; si la nota no esta agrupada con beam y es corchea/semicorchea, `drawFlag` pinta `flag8thUp`/`Down` o `flag16thUp`/`Down` anclado al extremo de la plica.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Primer frame previo a carga asincrona de JSON):** Si `paint()` se ejecuta antes de completar la carga asincrona de `bravura_metadata.json`, `SmuflGlyphPathEngine` opera de forma determinista con `SmuflFontMetadata.bravuraFallback`, que contiene las metricas exactas preextraidas del JSON oficial para los glifos esenciales.
- **FA-02 (Entorno de pruebas sin asset bundle o con carga explicita):** En tests unitarios, `BravuraFontLoader.loadFromBundle(bundle)` permite inyectar un `AssetBundle` controlado y `FontLoader` registra `Bravura.otf` en memoria.
- **FA-03 (Parametros invalidos de canvas):** Si `staffSpace <= 0`, `staffSpace.isNaN` o el `Size` del canvas es no finito, el motor aborta el trazo de forma segura sin lanzar excepciones.
