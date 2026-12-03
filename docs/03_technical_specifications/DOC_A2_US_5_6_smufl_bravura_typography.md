# Documentacion Tecnica: Tipografia SMuFL Canonica con Fuente Bravura (A2-US-5.6)

- **ID del Documento:** `DOC-SHEET-MUSIC-2026-56`
- **Titulo Oficial:** `Tipografia Musical SMuFL Canonica con Fuente Bravura y Anclajes de Metadata`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner / Arquitectura de Notacion`

---

## 1. Resumen Ejecutivo (Executive Summary)

La historia **A2-US-5.6** (Issue `#355`) migra el motor de renderizado de partituras de **Tunner** desde trazados geometricos aproximados dibujados manualmente hacia tipografia musical estandar **W3C SMuFL 1.4** respaldada por la fuente oficial **Bravura** (`Bravura.otf`, licencia SIL OFL 1.1) y sus metadatos metricos oficiales (`bravura_metadata.json`).

Esta evolucion elimina las inconsistencias visuales en claves, cabezas de nota, corchetes, alteraciones y silencios, garantizando alineacion exacta respecto a las lineas del pentagrama, conexion sin fisuras entre cabezas de nota, plicas y corchetes mediante anclajes canonicos (`stemUpSE`, `stemDownNW`, `stemUpNW`, `stemDownSW`), y dimensionamiento uniforme controlado por `engravingDefaults` y `glyphBBoxes`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
En la implementacion previa, `SmuflGlyphPathEngine` declaraba constantes de codepoints SMuFL pero dibujaba los glifos mediante primitivas vectoriales manuales (`drawOval`, `drawCircle`, `cubicTo`, `drawLine`). Esto provocaba discrepancias tipograficas frente al estandar de grabado musical profesional, ausencia de conexion optica precisa entre cabezas de nota y plicas segun la geometria real de la fuente, y duplicacion de metricas hardcodeadas no derivadas de `bravura_metadata.json`.

### 2.2 Fundamento Teorico / Tipografico SMuFL
En la especificacion **Standard Music Font Layout (SMuFL 1.4)** del W3C Music Notation Community Group:
1. **Unidad metrica fundamental (`staffSpace`, $sp$):** Es la distancia vertical entre dos lineas adyacentes del pentagrama de 5 lineas.
2. **Escala Em de fuente SMuFL:** Por definicion de la especificacion SMuFL, la altura de un pentagrama estandar de 5 lineas equivale exactamente a $4\,sp$, y el tamano `em` de la fuente corresponde a esa altura:
   $$\text{fontSize} = 4.0 \times \text{staffSpace}$$
3. **Transformacion de coordenadas de metadata a Canvas Flutter:**
   Los metadatos de `bravura_metadata.json` expresan coordenadas $(x_{\text{smufl}}, y_{\text{smufl}})$ en unidades de `staffSpace` con eje vertical positivo hacia arriba (Y-up) y origen $(0, 0)$ en el punto de referencia musical del glifo (por ejemplo: linea de Sol2 para `gClef`, linea de Fa3 para `fClef`, linea de Do para `cClef`, linea 3 para `restHalf`/`restQuarter`, linea 4 para `restWhole`, y centro vertical para cabezas de nota y alteraciones).
   Al mapear hacia el `Canvas` de Flutter (eje Y positivo hacia abajo, Y-down):
   $$\Delta x_{\text{canvas}} = (x_{\text{smufl}} - x_{\text{ref}}) \cdot \text{staffSpace}, \qquad \Delta y_{\text{canvas}} = -y_{\text{smufl}} \cdot \text{staffSpace}$$
   donde $x_{\text{ref}} = \frac{\text{bBoxSW}_x + \text{bBoxNE}_x}{2}$ cuando el elemento se posiciona centrado horizontalmente en `center.dx`.
4. **Alineacion de linea base alfabetica en `TextPainter`:**
   Al renderizar un caracter Unicode SMuFL con `TextPainter` a tamano $4 \cdot sp$, el origen vertical $y_{\text{smufl}} = 0$ coincide con la linea base alfabetica real (`computeDistanceToActualBaseline(TextBaseline.alphabetic)`). Por tanto:
   $$y_{\text{paint}} = y_{\text{origen}} - \text{baseline}_{\text{alphabetic}}$$
   garantizando que cada glifo repose exactamente sobre su linea o espacio canonico del pentagrama.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Assets Oficiales y Licencia):** El paquete debe incluir `assets/fonts/Bravura.otf`, `assets/fonts/bravura_metadata.json` y `assets/fonts/OFL_Bravura.txt`, declarados en `pubspec.yaml` bajo `flutter.fonts` (familia `Bravura`) y `flutter.assets`.
- **REQ-02 (Catalogo de Codepoints SMuFL 1.4):** `SmuflGlyphCodepoints` debe proveer constantes canonicas para claves (`U+E050`, `U+E062`, `U+E05C`), cabezas (`U+E0A2`, `U+E0A3`, `U+E0A4`), puntillo (`U+E1E7`), corchetes (`U+E240`..`U+E243`), alteraciones (`U+E260`..`U+E264`), silencios (`U+E4E3`..`U+E4E7`) y cifras de compas (`U+E080`..`U+E08B`).
- **REQ-03 (Parser y Modelo de Metadata):** `SmuflFontMetadata` debe parsear `bravura_metadata.json` extrayendo `engravingDefaults`, `glyphBBoxes`, `glyphAdvanceWidths` y `glyphsWithAnchors`, disponiendo ademas de una instancia constante sincrona `SmuflFontMetadata.bravuraFallback` con los valores oficiales exactos de Bravura para uso inmediato sin latencia de I/O en el primer frame.
- **REQ-04 (Renderizado Tipografico y Anclajes):** `SmuflGlyphPathEngine` debe renderizar los glifos SMuFL por codepoint mediante `TextPainter` con fuente `Bravura` (y cache acotado de layout) y posicionar plicas, corchetes, puntillos y lineas adicionales utilizando `stemUpSE`, `stemDownNW`, `stemUpNW`, `stemDownSW`, `glyphBBoxes` y `engravingDefaults` de `SmuflFontMetadata`.
- **REQ-05 (Integracion en `RealSheetMusicPainter`):** `RealSheetMusicPainter` debe usar los grosores de `engravingDefaults` (lineas del pentagrama, barras, beams) y los anclajes reales de `SmuflGlyphPathEngine` para plicas, corchetes, ligaduras y grupos de corcheas/semicorcheas.

### 3.2 Casos de Borde y Condiciones de Error
- **Dimensiones degeneradas (`staffSpace <= 0` o no finito):** Los metodos de dibujo retornan tempranamente sin lanzar excepciones.
- **Metadata parcial o ausente en JSON:** `SmuflFontMetadata.fromJsonMap` aplica valores seguros por defecto y conserva `engravingDefaults` validos.
- **Entorno de pruebas headless:** `BravuraFontLoader` expone carga inyectable desde `AssetBundle` y registro via `FontLoader` para que las pruebas puedan cargar tanto `bravura_metadata.json` como `Bravura.otf` de forma determinista.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Nucleo / Dominio de Notacion (`lib/core/notation/`)
Modulo Dart puro (cero dependencias de `flutter`, `dart:ui`, `dart:io` ni `features/`):
- `lib/core/notation/smufl_glyph_codepoints.dart`: catalogo de codepoints SMuFL 1.4, conversion a cadenas UTF-16 (`String.fromCharCode`), mapeo nombre-codepoint.
- `lib/core/notation/smufl_font_metadata.dart`: entidades inmutables `SmuflPoint`, `SmuflGlyphBBox`, `SmuflGlyphAnchors`, `SmuflEngravingDefaults`, `SmuflFontMetadata` con metodos de consulta de anclajes convertidos a offsets en unidades de `staffSpace`.

### 4.2 Capa de Presentacion (`lib/features/sheet_music/presentation/`)
- `lib/features/sheet_music/presentation/smufl/bravura_font_loader.dart`: registro singleton `SmuflMetadataRegistry` y cargador asincrono `BravuraFontLoader` sobre `AssetBundle` y `FontLoader`.
- `lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart`: motor de renderizado SMuFL con fuente `Bravura`, cache LRU/acotado de `TextPainter` por `(codepoint, staffSpace, color, fontFamily)` y calculo de anclajes reales desde `SmuflFontMetadata`.
- `lib/features/sheet_music/presentation/real_sheet_music_painter.dart`: consumo de `SmuflGlyphPathEngine` y `engravingDefaults` para pentagrama, claves, armaduras, cabezas, plicas, corchetes, barras de agrupacion (beams), silencios, alteraciones y lineas adicionales.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Cache de `TextPainter`:** Cada glifo a una escala `staffSpace` y `Color` dada se maqueta (`layout()`) una sola vez y se reutiliza en los repintados posteriores (capacidad acotada para evitar crecimiento ilimitado en memoria).
- **Capa Estatica Cacheada:** En conjunto con `A2-US-1.6`, el pentagrama estatico con glifos Bravura se graba en `ui.Picture` y solo se invalida ante cambios estructurales, manteniendo 60/120 FPS en el overlay dinamico.
- **Carga de Metadata en Arranque:** `SmuflFontMetadata.bravuraFallback` evita bloqueos sincronos en `paint()`; `BravuraFontLoader.ensureLoaded()` carga el JSON completo en segundo plano sin bloquear el hilo de UI.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] `test/features/sheet_music/a2_us_5_6_smufl_bravura_test.dart`: valida presencia de `Bravura.otf`, `bravura_metadata.json`, `OFL_Bravura.txt` y registros en `pubspec.yaml`, carga real del JSON oficial, verificacion exacta de anclajes (`stemUpSE`, `stemDownNW`, `stemUpNW`, `stemDownSW`) y `glyphBBoxes`, y renderizado por codepoint SMuFL de claves (`U+E050`, `U+E062`, `U+E05C`), cabezas (`U+E0A2`..`U+E0A4`), alteraciones (`U+E260`..`U+E262`), silencios (`U+E4E3`..`U+E4E7`), puntillos (`U+E1E7`) y corchetes (`U+E240`..`U+E243`).
- [x] Regresion completa de `test/features/sheet_music/` y pruebas de arquitectura `test/core/architecture/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Standard Music Font Layout (SMuFL) 1.4 Specification* - W3C Music Notation Community Group.
2. *Bravura Font & Metadata Repository* - Steinberg Media Technologies GmbH (`steinbergmedia/bravura`, SIL Open Font License 1.1).
3. *Flutter TextPainter & FontLoader API Documentation*.
