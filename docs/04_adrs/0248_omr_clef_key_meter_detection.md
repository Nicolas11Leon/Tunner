# ADR 0248: Deteccion OMR de Clave, Armadura y Compas sobre Primitivas Vectoriales y Bitmap

- **Estado:** `Approved`
- **Fecha:** `2026-12-02`
- **Dominio:** `Universal Importer / Vector & Bitmap OMR`

## Contexto y Problema
El motor OMR (`VectorOmrEngine`) y el decodificador PDF (`PdfScoreParser`) asumian de manera fija Clave de Sol (`Mi4` en Linea 1), armadura neutra (`0` alteraciones) y compas `4/4`. Ademas, `PdfScoreParser` descartaba bloques de texto `BT ... ET` (donde `CanonicalPdfExporter` escribe numerador y denominador del compas) y descartaba trazos curvos abiertos de claves y bemoles, mientras que los bemoles cerrados de la armadura generaban falsas cabezas de nota. Tampoco existia soporte para procesar partituras sinteticas en formato bitmap.

## Decision
1. Extender `VectorOmrEngine` en Pure Dart (sin dependencias UI ni nativas) para ejecutar un pipeline determinista de analisis de cabecera de pentagrama en orden izquierda-a-derecha: deteccion de clave (`ClefType.treble`, `bass`, `alto`, `tenor`), deteccion de armadura (`-7..+7` quintas) validada contra tablas canonicas por clave, y deteccion de compas (`TimeSignature`) a partir de texto PDF, trazos vectoriales o glifos bitmap.
2. Incorporar `ClefType clef` en `MeasureEntity` (`score_tree.dart`) con valor por defecto `ClefType.treble` y serializacion retrocompatible, poblando `keySignatureFifths`, `timeSignature` y `HierarchicalScore.keyMap`.
3. Extender `PdfScoreParser` para extraer `OmrTextElement` (`BT ... ET`) y `OmrGlyphPrimitive` (subpaths curvos) conservando intacta la semantica existente de `OmrLine` y `OmrRect`.
4. Incorporar un decodificador raster Pure Dart (`OmrBitmap` y `VectorOmrEngine.analyzeBitmap`) que convierte mapas de bits sinteticos en sistemas de pentagramas, componentes de cabecera y primitivas de notas utilizando la misma logica de teorizacion musical (`core/domain/theory/theory.dart`).
5. Ampliar `CanonicalPdfExporter` para renderizar claves `alto` y `tenor` y sus armaduras canonicas, habilitando round-trip PDF completo para las cuatro claves principales.

## Consecuencias
- **Positivas:** Precision real en partituras escritas en claves de Sol, Fa, Do en 3a y Do en 4a, respeto de armaduras con sostenidos y bemoles, soporte de multiples metricas (`3/4`, `6/8`, `2/4`, `5/4`, `9/8`, etc.), eliminacion de falsas notas provocadas por puntos de Clave de Fa o bucles de bemoles, y validacion reproducible sobre corpus vectorial y bitmap 100% offline.
- **Negativas / Compromisos:** Las partituras sin clave ni compas explicitos en la cabecera siguen asumiendo `treble` y `4/4` (o el compas de respaldo provisto) por compatibilidad hacia atras con pruebas y documentos sinteticos minimos.
