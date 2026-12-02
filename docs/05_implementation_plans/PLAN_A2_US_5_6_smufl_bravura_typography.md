# Plan de Implementacion: A2-US-5.6 Tipografia SMuFL con Bravura

- **ID del Plan:** `PLAN-FASE5-SHEET-MUSIC-2026-56`
- **Titulo de la Implementacion:** `Tipografia Musical SMuFL Canonica con Fuente Bravura y Anclajes de Metadata`
- **Fase del Proyecto:** `Fase 5`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0250_smufl_bravura_typography_and_glyph_anchors.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_6_smufl_bravura_typography.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Reemplazar los trazos geometricos dibujados manualmente en `SmuflGlyphPathEngine` por renderizado tipografico SMuFL 1.4 real utilizando la fuente oficial **Bravura** (licencia SIL Open Font License 1.1) y su archivo de metadatos oficial (`bravura_metadata.json`), calculando posiciones, anclajes de plicas (`stemUpSE`, `stemDownNW`), anclajes de corchetes (`stemUpNW`, `stemDownSW`), cajas delimitadoras (`glyphBBoxes`) y grosores de grabado (`engravingDefaults`) de forma determinista y basada en `staffSpace` ($1\text{ em} = 4 \cdot \text{staffSpace}$).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Incorporacion de `assets/fonts/Bravura.otf`, `assets/fonts/bravura_metadata.json` y `assets/fonts/OFL_Bravura.txt` en el repositorio y declaracion en `pubspec.yaml` (`fonts` y `assets`).
  - Modelos puros de dominio en `lib/core/notation/`:
    - `smufl_glyph_codepoints.dart`: catalogo canonico de codepoints SMuFL 1.4 (`U+E050`, `U+E062`, `U+E05C`, cabezas de nota, puntillos, corchetes, alteraciones, silencios y cifras de compas).
    - `smufl_font_metadata.dart`: parser y modelo inmutable de `bravura_metadata.json` (`glyphsWithAnchors`, `glyphBBoxes`, `glyphAdvanceWidths`, `engravingDefaults`) con fallback sincrono verificado contra el JSON oficial.
  - Cargador de assets y fuente en `lib/features/sheet_music/presentation/smufl/bravura_font_loader.dart` (`AssetBundle` y `FontLoader` para entorno runtime y de pruebas).
  - Refactorizacion de `lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart` y `lib/features/sheet_music/presentation/real_sheet_music_painter.dart` para renderizar glifos SMuFL por codepoint con fuente `Bravura`, cache de `TextPainter` y geometria derivada de `SmuflFontMetadata`.
  - Suite de pruebas en `test/features/sheet_music/a2_us_5_6_smufl_bravura_test.dart` y verificacion de regresion en `test/features/sheet_music/`.
  - Documentacion tecnica, ADR `0250` y Caso de Uso `235`.
- **Excluido (Out-of-Scope):**
  - Exportacion vectorial PDF (`CanonicalPdfExporter`) y su flujo PostScript independiente.
  - Reconocimiento optico OMR (`VectorOmrEngine`) o parsers externos (MusicXML/MIDI/ABC).

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5`
  - Flutter SDK: canal estable oficial (`TextPainter`, `FontLoader`, `AssetBundle`, `Canvas`).
  - Tipografia: **Bravura** (Steinberg Media Technologies GmbH, SIL OFL 1.1) + `bravura_metadata.json` oficial SMuFL.
- **Riesgo Tecnologico:**
  - Cero dependencias nativas C/FFI nuevas y cero dependencias externas en `pubspec.yaml`.
  - Carga 100% offline desde assets empaquetados; la capa `lib/core/notation/` permanece en Dart puro sin importar `flutter` ni `dart:ui` ni `dart:io`, cumpliendo `ARCH-1`.
  - El cache de `TextPainter` parametrizado por `(codepoint, staffSpace, color)` evita relayout en bucles de pintura de 60/120 FPS.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio / Notacion Pura (`lib/core/notation/`)
- [x] Definir `SmuflGlyphCodepoints` con los codepoints canonicos SMuFL 1.4 y mapeo bidireccional nombre-codepoint.
- [x] Implementar `SmuflFontMetadata`, `SmuflGlyphBBox`, `SmuflGlyphAnchors`, `SmuflEngravingDefaults` y `SmuflPoint` en Dart puro con deserializacion de `bravura_metadata.json` y fallback sincrono exacto.
- [x] Implementar conversion determinista de coordenadas SMuFL (Y-up en staff spaces) a sistema Canvas Flutter (Y-down en pixeles).

### Paso 2: Registro de Assets y Cargador (`assets/fonts/`, `pubspec.yaml`, `presentation/smufl/`)
- [x] Incorporar `assets/fonts/Bravura.otf`, `assets/fonts/bravura_metadata.json` y `assets/fonts/OFL_Bravura.txt`.
- [x] Registrar `Bravura` en `pubspec.yaml` bajo `flutter.fonts` y los metadatos/licencia bajo `flutter.assets`.
- [x] Implementar `BravuraFontLoader` para carga asincrona desde `AssetBundle` y registro en `FontLoader` / `SmuflMetadataRegistry`.

### Paso 3: Capa de Presentacion (`SmuflGlyphPathEngine` y `RealSheetMusicPainter`)
- [x] Escribir primero la prueba `test/features/sheet_music/a2_us_5_6_smufl_bravura_test.dart`.
- [x] Refactorizar `SmuflGlyphPathEngine` para renderizar glifos SMuFL reales por codepoint (`U+E050`, `U+E062`, `U+E05C`, `U+E0A2`..`U+E0A4`, `U+E1E7`, `U+E240`..`U+E243`, `U+E260`..`U+E264`, `U+E4E3`..`U+E4E7`) usando `Bravura` (`fontSize = 4 * staffSpace`) y anclajes de `SmuflFontMetadata`.
- [x] Actualizar `RealSheetMusicPainter` para utilizar los anclajes (`stemUpSE`, `stemDownNW`), longitudes de corchete/beam y grosores de pentagrama/lineas adicionales derivados de `SmuflFontMetadata`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [x] Ejecutar `flutter analyze --no-fatal-infos` (cero errores o advertencias).
- [x] Ejecutar `flutter test test/features/sheet_music/` y pruebas de arquitectura (`test/core/architecture/`).

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base de `origin/qa` (`bbc79a4`) previo a la creacion de la rama `audit2/p5/us-5-6-tipografia-smufl-con-bravura`.
- **Mitigacion Inmediata:** Reversion de los commits de la rama de trabajo o inyeccion de una instancia personalizada de `SmuflGlyphPathEngine` en `RealSheetMusicPainter`.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a `AGENTS.md` (cero emojis, arquitectura limpia, cero magic numbers sin documentar).
- [x] `Bravura.otf`, `bravura_metadata.json` y `OFL_Bravura.txt` presentes en `assets/fonts/` y registrados en `pubspec.yaml`.
- [x] `SmuflGlyphPathEngine` renderiza glifos SMuFL por codepoint usando `Bravura` y anclajes de metadata (`stemUpSE`, `stemDownNW`, `glyphBBoxes`, `engravingDefaults`).
- [x] `dart format`, `flutter analyze --no-fatal-infos` y `flutter test test/features/sheet_music/` pasando al 100%.
- [x] Documentacion tecnica, ADR `0250` y Caso de Uso `235` redactados y verificados.
