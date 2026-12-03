# Caso de Uso 233: Deteccion OMR de Clave, Armadura y Compas en Partituras Vectoriales y Bitmap

- **ID:** `UC-233`
- **Historia Relacionada:** `A2-US-5.8` (`#357`)
- **Actor Principal:** Musico / Estudiante o Agente MCP que importa una partitura PDF, vectorial o bitmap
- **Actores Secundarios:** `PdfScoreParser`, `VectorOmrEngine`, `CanonicalPdfExporter`, `theory.Key` / `theory.KeyMap`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Usuario["Usuario / Agente MCP"]
    PDF["Archivo PDF Vectorial"]
    Geom["Primitivas Vectoriales / Bitmap"]

    subgraph OMR["Modulo OMR (VectorOmrEngine + PdfScoreParser)"]
        UC1(("UC-233.1: Extraer Pentagramas y Cabecera"))
        UC2(("UC-233.2: Detectar Clave (Sol, Fa, Do 3a/4a)"))
        UC3(("UC-233.3: Detectar Armadura Canonica (# / b)"))
        UC4(("UC-233.4: Detectar Metrica de Compas"))
        UC5(("UC-233.5: Mapear Notas con Clave y Armadura"))
    end

    Usuario --> PDF
    Usuario --> Geom
    PDF --> UC1
    Geom --> UC1
    UC1 --> UC2
    UC2 --> UC3
    UC3 --> UC4
    UC4 --> UC5
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
    participant Caller as PdfScoreParser / Cliente OMR
    participant Engine as VectorOmrEngine
    participant Header as Detector Cabecera (Clef/Key/Meter)
    participant Theory as Core Theory (Key / SpelledPitch)
    participant Score as HierarchicalScore

    Caller->>Engine: analyzeGeometricElements(lines, rects, texts, glyphs) o analyzeBitmap(bitmap)
    Engine->>Engine: Detectar sistemas de 5 lineas equidistantes (StaffSystem)
    loop Por cada StaffSystem
        Engine->>Header: _detectClefForStaff(startX..startX+7*sp)
        Header-->>Engine: ClefType (treble | bass | alto | tenor) + clefEndX
        Engine->>Header: _detectKeySignatureForStaff(clefEndX, clef)
        Header-->>Engine: keySignatureFifths (-7..+7) + keySigEndX
        Engine->>Header: _detectTimeSignatureForStaff(keySigEndX)
        Header-->>Engine: TimeSignature (4/4, 3/4, 6/8, 2/4, 5/4, ...) + headerEndX
        Engine->>Engine: Detectar barras de compas (x > headerEndX)
        loop Por cada compas tras headerEndX
            Engine->>Engine: Filtrar cabezas de nota y detectar alteraciones incidentales
            Engine->>Theory: Deletrear nota segun ClefType + Key.fromFifths + incidental
            Theory-->>Engine: Nota canonica (ej. Fa#4, Sib2, Do4)
        end
    end
    Engine-->>Caller: OmrAnalysisResult(score, staffHeaders)
    Caller-->>Score: Construir HierarchicalScore con clef, keySignatureFifths, keyMap y timeSignature reales
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
- La entrada es un documento PDF con flujos vectoriales validos, un conjunto de primitivas `OmrLine` / `OmrRect` / `OmrTextElement` / `OmrGlyphPrimitive`, o un `OmrBitmap` valido (`width > 0`, `height > 0`).
- La partitura contiene al menos un sistema de pentagrama valido compuesto por 5 lineas horizontales paralelas equidistantes.

### Postcondiciones
- Cada `MeasureEntity` contiene la clave detectada (`clef`), la armadura (`keySignatureFifths` en `[-7, +7]`) y la metrica (`timeSignature`) reales en lugar de valores fijos por defecto.
- `HierarchicalScore.keyMap` refleja las armaduras detectadas.
- Las notas dentro de cada compas estan deletreadas conforme a la clave y armadura detectadas (mas alteraciones incidentales locales) y sus duraciones no exceden `timeSignature.totalTicks`.
- Ningun glifo de clave, armadura o compas genera falsas notas en el primer compas.

---

## 4. Flujo Principal

1. El cliente invoca `PdfScoreParser.parseScoreData`, `VectorOmrEngine.analyzeGeometricElements` o `VectorOmrEngine.analyzeBitmap`.
2. Si la entrada es un `OmrBitmap`, el preprocesador localiza las 5 lineas horizontales mediante proyeccion horizontal, remueve los trazos de pentagrama preservando simbolos cruzados y extrae primitivas de lineas, cabezas de nota y componentes de cabecera.
3. Para cada `StaffSystem`, el motor inspecciona el margen izquierdo (`staff.startX`) y clasifica la clave (`treble`, `bass`, `alto`, `tenor`).
4. A la derecha de la clave (`clefEndX`), detecta sostenidos o bemoles y valida su posicion en semiespacios contra la tabla canonica de la clave activa para calcular `keySignatureFifths`.
5. A la derecha de la armadura (`keySigEndX`), lee la indicacion de compas desde texto PDF (`OmrTextElement`), trazos vectoriales o digitos rasterizados.
6. Delimita `headerEndX` y divide el resto del pentagrama por barras de compas verticales reales.
7. En cada compas, extrae cabezas de nota, plicas, corchetes/barras y alteraciones incidentales, mapea cada coordenada Y al paso diatonico real de la clave y aplica la ortografia tonal de la armadura.
8. Consolida `HierarchicalScore` y `OmrAnalysisResult`.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Ausencia de compas explicito en sistemas posteriores o documentos simples):** Si un sistema secundario omite la indicacion de compas, hereda la metrica del sistema previo; si ningun sistema la declara, usa `fallbackTimeSignature` (`4/4`).
- **FA-02 (Ausencia de clave o armadura explicitas):** Si no hay glifo de clave ni alteraciones de armadura, asume `ClefType.treble` y `keySignatureFifths = 0`.
- **FE-01 (Sin pentagramas validos):** Si no se detectan 5 lineas equidistantes validas, el motor lanza `FormatException` sin fabricar partituras ficticias.
