# Documentacion Tecnica: OMR con Deteccion de Clave, Armadura y Compas (A2-US-5.8)

## Metadatos del Documento

- **ID del Documento:** `DOC-OMR-2026-58`
- **Titulo Oficial:** `Motor OMR Vectorial y Raster con Deteccion de Clave, Armadura y Compas`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define el diseno matematico, geometrico y arquitectonico para resolver las limitaciones del motor de Reconocimiento Optico Musical (`VectorOmrEngine` y `PdfScoreParser`) bajo la historia **A2-US-5.8** (`#357`). El sistema evoluciona desde un parser acoplado a Clave de Sol fija, armadura nula y compas `4/4` por defecto hacia un analizador capaz de reconocer de forma autonoma la clave (`treble`, `bass`, `alto`, `tenor`), la armadura de clave (`-7..+7` quintas) en posiciones canonicas y la indicacion de compas (`4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `9/8`, etc.), tanto sobre primitivas vectoriales PDF como sobre mapas de bits sinteticos en Dart puro.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. **Clave unica hardcodeada:** `_mapYToSolfegeNote` asumia siempre Clave de Sol (`Mi4 = 30` en la Linea 1), produciendo transpuestos erroneos en partituras escritas en Clave de Fa, Do en 3a (alto) o Do en 4a (tenor).
2. **Ceguera a la armadura de clave:** Los sostenidos y bemoles situados tras la clave no se clasificaban, por lo que `keySignatureFifths` permanecia en `0`, las notas diatonicas carecian de alteracion de armadura y los bucles cerrados de bemoles (`b`) se confundian con cabezas de nota falsas.
3. **Metrica fija en `4/4`:** `PdfScoreParser` ignoraba los objetos de texto PDF (`BT ... ET`) y llamaba a `VectorOmrEngine` con `TimeSignature.commonTime44`, impidiendo importar compases de `3/4`, `6/8`, `2/4`, `5/4` u otros metros compuestos o irregulares.
4. **Ausencia de soporte para partituras raster sinteticas:** El modulo OMR carecia de un preprocesador binario/escala de grises para validar y decodificar partituras renderizadas en matriz de pixeles.

### 2.2 Fundamento Teorico / Musical
Para cualquier pentagrama de 5 lineas equidistantes con espaciado $s = \text{staffSpace}$ y ordenada inferior $y_0 = \text{bottomY}$ (en coordenadas ascendentes), el desplazamiento en semiespacios diatonicos de cualquier centro vertical $y$ es:
$$\Delta_h = \operatorname{round}\left(\frac{y - y_0}{s / 2}\right)$$

El paso diatonico absoluto $\text{step}_{\text{abs}} = \text{octave} \cdot 7 + \text{diatonicIndex}$ se obtiene sumando el paso de referencia de la Linea 1 segun la clave detectada:
- Clave de Sol (`treble`, Sol4 en Linea 2): $\text{ref} = 30$ (`Mi4`)
- Clave de Fa (`bass`, Fa3 en Linea 4): $\text{ref} = 18$ (`Sol2`)
- Clave de Do en 3a (`alto`, Do4 en Linea 3): $\text{ref} = 24$ (`Fa3`)
- Clave de Do en 4a (`tenor`, Do4 en Linea 4): $\text{ref} = 22$ (`Re3`)

Las posiciones canonicas de armadura en semiespacios $\Delta_h$ sobre $y_0$ son:
- `treble`: sostenidos `[8, 5, 9, 6, 3, 7, 4]`, bemoles `[4, 7, 3, 6, 2, 5, 1]`
- `bass`: sostenidos `[6, 3, 7, 4, 1, 5, 2]`, bemoles `[2, 5, 1, 4, 0, 3, -1]`
- `alto`: sostenidos `[7, 4, 8, 5, 2, 6, 3]`, bemoles `[3, 6, 2, 5, 1, 4, 0]`
- `tenor`: sostenidos `[2, 6, 3, 7, 4, 8, 5]`, bemoles `[5, 8, 4, 7, 3, 6, 2]`

Una vez determinados `fifths` $\in [-7, 7]$ y la secuencia diatonica de `Key.fromFifths(fifths)`, cada grado natural adquiere su alteracion de armadura salvo anulacion o modificacion explicita por alteracion incidental (`#`, `b`, `n`) en el mismo compas.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Deteccion de Clave):** Detectar `ClefType.treble`, `ClefType.bass`, `ClefType.alto` y `ClefType.tenor` en la zona izquierda del sistema (`[startX, startX + 7*s]`) mediante analisis de envolvente vertical, puntos gemelos en espacios 3-4 (Fa), barras verticales paralelas con centro en Linea 3 vs Linea 4 (Do) y proyecciones raster o texto SMuFL.
- **REQ-02 (Deteccion de Armadura):** Identificar secuencias consecutivas de sostenidos o bemoles inmediatamente despues de la clave, validar sus $\Delta_h$ contra la tabla canonica de la clave activa y asignar `keySignatureFifths` y `KeyMap`.
- **REQ-03 (Deteccion de Compas):** Extraer numerador y denominador desde `OmrTextElement` (`BT ... ET`), trazos vectoriales o componentes bitmap mediante clasificador topologico/zonal de digitos (`0..9`, `12`, `C`), generando `TimeSignature(numerator, denominator)` y evitando asumir `4/4` cuando existe indicacion explicita.
- **REQ-04 (Aislamiento de Cabecera e Incidentales):** Excluir del conteo de notas las primitivas consumidas por clave, armadura, indicacion de compas y alteraciones incidentales previas a una cabeza de nota.
- **REQ-05 (Soporte Bitmap Pure Dart):** Proveer `OmrBitmap` y `VectorOmrEngine.analyzeBitmap` / `processBitmap` usando proyeccion horizontal de pentagramas, remocion de lineas por run-length y etiquetado de componentes conectados sin dependencias UI ni nativas.

### 3.2 Casos de Borde y Condiciones de Error
- **Partitura sin indicacion de compas explicita:** Hereda la metrica del sistema anterior en partituras multisistema o usa `fallbackTimeSignature` (`4/4` por defecto) para mantener retrocompatibilidad.
- **Partitura sin clave explicita:** Asume `ClefType.treble` por defecto.
- **Bitmap o flujo vectorial sin 5 lineas paralelas equidistantes:** Lanza `FormatException` descriptiva sin fabricar notas ficticias.
- **Silencios y compases vacios:** Rellenan exactamente `timeSignature.totalTicks` segun el compas detectado (e.g., `12` ticks en `3/4` o `6/8`, `8` ticks en `2/4`, `20` ticks en `5/4`, `18` ticks en `9/8`).

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/features/sheet_music/domain/` y `lib/features/universal_importer/domain/`)
- `MeasureEntity` incorpora `ClefType clef` (default `ClefType.treble`).
- `VectorOmrEngine` permanece en Pure Dart apoyandose exclusivamente en `dart:math`, `dart:typed_data` y `core/domain/theory/theory.dart`.
- `OmrAnalysisResult` expone `HierarchicalScore`, la lista de `OmrStaffHeader` por sistema y los valores primarios detectados (`detectedClef`, `detectedKeySignatureFifths`, `detectedTimeSignature`).

### 4.2 Capa de Infraestructura / Datos (`lib/features/universal_importer/data/`)
- `PdfScoreParser` mantiene un estado basico de matriz de texto (`BT`, `ET`, `Tf`, `Tm`, `Td`, `TD`, `T*`, `Tj`, `TJ`) combinado con la matriz CTM vigente para emitir `OmrTextElement`, y emite `OmrGlyphPrimitive` para subpaths curvos (abiertos o cerrados) de simbolos musicales.

### 4.3 Capa de Presentacion
- No requiere cambios directos en widgets Flutter; los viewmodels y la vista de importacion consumen `ParsedScoreResult` y `HierarchicalScore` enriquecidos de manera transparente.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Ejecucion Offline y No Bloqueante:** Complejidad lineal $O(N)$ respecto al numero de primitivas geometricas o pixeles del bitmap, apta para ejecutarse en Isolates de importacion sin dependencias externas.
- **Memoria Determinista:** Uso de `Uint8List` e `Int32List` planos en el etiquetado de componentes conectados de `OmrBitmap`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] Corpus de 10 partituras vectoriales sinteticas y bitmap en `test/features/universal_importer/a2_us_5_8_omr_clef_key_meter_test.dart` cubriendo claves (`treble`, `bass`, `alto`, `tenor`), armaduras (`+1..+4` sostenidos, `-1..-4` bemoles) y compases (`4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `9/8`).
- [ ] Pruebas de regresion de `test/features/universal_importer/` y `test/core/architecture/`.
- [ ] Verificacion con `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Behind Bars: The Definitive Guide to Music Notation* - Elaine Gould (posicionamiento canonico de claves y armaduras).
2. *Standard Music Font Layout (SMuFL)* - W3C Music Notation Community Group.
3. *ISO 32000-1: Portable Document Format (PDF 1.7)* - Seccion 9 (Text Operators) y Seccion 8 (Graphics).
