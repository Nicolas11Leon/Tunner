# Plan de Implementacion: A2-US-5.8 OMR con Deteccion de Clave, Armadura y Compas

## Metadatos del Plan

- **ID del Plan:** `PLAN-FASE5-OMR-CLEF-KEY-METER-2026-58`
- **Titulo de la Implementacion:** Reconocimiento Optico Musical (OMR) Vectorial y Raster con Deteccion de Clave, Armadura y Compas
- **Fase del Proyecto:** Fase 5 (Auditoria v2 - Epica P5 / Notacion y Formatos)
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0248](../04_adrs/0248_omr_clef_key_meter_detection.md)
- **Documento Funcional Base:** [DOC_A2_US_5_8_omr_clef_key_meter_detection.md](../03_technical_specifications/DOC_A2_US_5_8_omr_clef_key_meter_detection.md)
- **Caso de Uso Asociado:** [233_uc_omr_clef_key_meter_detection.md](../02_use_cases/233_uc_omr_clef_key_meter_detection.md)
- **Issue GitHub:** `#357`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Dotar al motor OMR del repositorio (`VectorOmrEngine` y `PdfScoreParser`, en coordinacion con `CanonicalPdfExporter` y `MeasureEntity`) de deteccion determinista y 100% offline de:
1. **Clave musical** al inicio del sistema de pentagrama: Clave de Sol (`treble`), Clave de Fa (`bass`), Clave de Do en 3a (`alto`) y Clave de Do en 4a (`tenor`), ajustando el paso diatonico de referencia de la Linea 1.
2. **Armadura de clave** (`keySignatureFifths` en `[-7, +7]`): deteccion de sostenidos (`#`) y bemoles (`b`) en posiciones canonicas especificas para cada clave, propagacion a `MeasureEntity.keySignatureFifths`, `HierarchicalScore.keyMap` y ortografia de notas resultantes.
3. **Metrica de compas** (`TimeSignature`): deteccion de numerador y denominador reales (`4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `9/8`, `12/8`, etc.) tanto desde operadores de texto PDF (`BT ... ET`), trazos vectoriales o componentes bitmap, eliminando la suposicion fija de `4/4`.
4. **Preprocesamiento raster sintetico (`OmrBitmap`)**: extraccion de lineas de pentagrama, eliminacion de lineas por run-length y clasificacion determinista de simbolos de cabecera y notas sobre mapas de bits binarios/escala de grises en Pure Dart.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/features/sheet_music/domain/score_tree.dart`: soporte opcional de `ClefType clef` en `MeasureEntity` (default `ClefType.treble`) y `primaryClef` en `HierarchicalScore` manteniendo compatibilidad total con mapas JSON legacy.
  - `lib/features/universal_importer/domain/vector_omr_engine.dart`: entidades `OmrTextElement`, `OmrGlyphPrimitive`, `OmrBitmap`, `OmrStaffHeader`, `OmrAnalysisResult`; algoritmos de deteccion de clave, armadura, metrica, alteraciones incidentales y notas; metodo `analyzeBitmap` / `processBitmap`.
  - `lib/features/universal_importer/data/pdf_score_parser.dart`: extraccion de elementos de texto con coordenadas CTM/matriz de texto (`BT ... ET`) y primitivas de curva (`OmrGlyphPrimitive`) para alimentar a `VectorOmrEngine`.
  - `lib/features/universal_importer/domain/canonical_pdf_exporter.dart`: soporte de renderizado vectorial para claves `alto` y `tenor` ademas de `treble` y `bass`, armaduras canonicas por clave y omision de alteraciones redundantes ya cubiertas por la armadura.
  - `lib/mcp/modules/importers_omr_mcp_module.dart`: exposicion de metadatos de clave/armadura/compas detectados en el resumen MCP cuando aplique.
  - `test/features/universal_importer/a2_us_5_8_omr_clef_key_meter_test.dart`: corpus de 10 partituras vectoriales sinteticas y bitmap validando clave, armadura, compas y alturas resultantes.
- **Excluido (Out-of-Scope):**
  - Redes neuronales externas, modelos pesados ONNX/TFLite o llamadas a APIs en la nube.
  - Correccion de perspectiva fotografica o binarizacion adaptativa de fotografias con iluminacion irregular.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5`
  - Flutter SDK: Canal estable instalado localmente.
  - Dependencias: unicamente bibliotecas estandar (`dart:math`, `dart:typed_data`, `dart:convert`) y dominio puro `lib/core/domain/theory/theory.dart`. Cero dependencias nuevas en `pubspec.yaml`.
- **Riesgo Tecnologico:**
  - Cero dependencias nativas FFI nuevas.
  - Ejecucion pura en Dart compatible con Isolates headless y MCP CLI sin `dart:ui` ni `package:flutter`.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion y Pruebas Previas (TDD)
- [x] Redactar plan, especificacion tecnica, ADR 0248 y caso de uso 233 sin emojis.
- [ ] Crear `test/features/universal_importer/a2_us_5_8_omr_clef_key_meter_test.dart` con el corpus de 10 partituras vectoriales y bitmap (claves `treble`, `bass`, `alto`, `tenor`; sostenidos y bemoles en posiciones canonicas; compases `4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `9/8`).

### Paso 2: Capa de Dominio (`ScoreTree`, `VectorOmrEngine`, `CanonicalPdfExporter`)
- [ ] Incorporar `ClefType clef` en `MeasureEntity` (`score_tree.dart`) preservando retrocompatibilidad.
- [ ] Implementar en `VectorOmrEngine` los detectores de cabecera de pentagrama (`_detectClefForStaff`, `_detectKeySignatureForStaff`, `_detectTimeSignatureForStaff`), la segmentacion de `headerEndX` para evitar falsas cabezas de nota en glifos de clave/armadura/compas, y el mapeo diatonico con `Key.fromFifths(fifths)` y alteraciones incidentales.
- [ ] Implementar `OmrBitmap` y `analyzeBitmap` / `processBitmap` en Pure Dart para proyeccion horizontal de pentagramas, remocion de lineas y extraccion de simbolos/notas.
- [ ] Ampliar `CanonicalPdfExporter` para renderizar `alto` y `tenor` con sus posiciones canonicas de armadura.

### Paso 3: Capa de Infraestructura / Datos (`PdfScoreParser` y `ImportersOmrMcpModule`)
- [ ] Extender `PdfScoreParser` para extraer `OmrTextElement` de bloques `BT ... ET` y `OmrGlyphPrimitive` de trazos curvos de clave/glifos sin alterar `OmrRect` existentes.
- [ ] Pasar `timeSignature: null` desde `PdfScoreParser` a `VectorOmrEngine` para activar la autodeteccion de compas en PDFs sin forzar `4/4`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos` (0 advertencias ni errores).
- [ ] Ejecutar `flutter test` sobre los tests OMR, `universal_importer`, `sheet_music` y arquitectura.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `bbc79a4` en `origin/qa`.
- **Mitigacion Inmediata:** Reversion atomica de los commits en la rama `audit2/p5/us-5-8-omr-con-deteccion-de-clave-armadura` mediante `git reset --hard origin/qa` o `git revert` antes del merge.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Cumplimiento estricto de `AGENTS.md` (cero emojis, Clean Architecture, Pure Dart en dominio).
- [ ] Deteccion verificada de claves `treble`, `bass`, `alto` y `tenor`.
- [ ] Deteccion verificada de armaduras con sostenidos y bemoles en posiciones canonicas segun clave.
- [ ] Deteccion verificada de compases (`4/4`, `3/4`, `6/8`, `2/4`, `5/4`, `9/8`, etc.) sin asumir `4/4` fijo.
- [ ] Corpus de 10 partituras vectoriales/bitmap y suite completa `universal_importer` pasando al 100%.
- [ ] `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos` en verde.
