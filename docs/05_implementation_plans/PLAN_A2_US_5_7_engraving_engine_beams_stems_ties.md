# Plan de Implementacion: A2-US-5.7 Motor de Grabado (Alteraciones, Figuras, Barras, Plicas, Ligaduras y Voces)

- **ID del Plan:** `PLAN-FASE5-SHEET-MUSIC-2026-57`
- **Titulo de la Implementacion:** `Motor de Grabado Musical: Alteraciones, Figuras, Barras, Plicas, Ligaduras y Voces`
- **Fase del Proyecto:** `Fase 5`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0251_engraving_engine_accidentals_beaming_and_voices.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_7_engraving_engine_beams_stems_ties.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Implementar en `lib/core/notation/` y `lib/features/sheet_music/` el motor de grabado musical canonico de **Tunner**, garantizando ortografia correcta de alteraciones segun armadura y estado por compas, cobertura completa de figuras ritmicas y puntillos simples/dobles, agrupacion metrica de barras (`beaming`) con plicas extendidas exactamente hasta la barra, ligaduras de prolongacion intra e inter-compas en la misma voz, orientacion de plicas por voz y unificacion de plicas con desplazamiento de segundos en acordes.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `lib/core/notation/measure_accidental_resolver.dart`: algoritmo canonico puro de alteraciones por compas, armadura (`keySignatureFifths`) y supresion de redundantes/emision de becuadros.
  - `lib/core/notation/engraving_rules.dart`: tabla de figuras y puntillos (legacy `1/16` y `PPQ = 960`), agrupacion de barras por metrica, planificacion de voces/acordes/segundas y resolucion de ligaduras intra e inter-compas.
  - Ampliacion menor de `SmuflGlyphCodepoints` y `SmuflFontMetadata.bravuraFallback` para `flag32nd`/`64th` y `rest32nd`/`64th`.
  - Actualizacion de `lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart` y `lib/features/sheet_music/presentation/real_sheet_music_painter.dart` con `computeEngravingLayout(Size)` determinista.
  - Suite de pruebas `test/features/sheet_music/a2_us_5_7_engraving_engine_test.dart`.
  - Documentacion (`PLAN`, `DOC`, `ADR 0251`, `UC-236`).
- **Excluido (Out-of-Scope):**
  - Reconocimiento optico OMR (`A2-US-5.8`) y DSL de partituras (`A2-US-5.9`).
  - Exportacion PDF/MusicXML/ABC fuera de `lib/core/notation/` y `lib/features/sheet_music/`.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.5`
  - Flutter SDK: canal estable oficial (`Canvas`, `CustomPainter`, `TextPainter`).
  - Tipografia: Bravura SMuFL 1.4 (`assets/fonts/Bravura.otf` y `bravura_metadata.json`).
- **Riesgo Tecnologico:**
  - Cero dependencias nuevas en `pubspec.yaml` y cero dependencias nativas.
  - `lib/core/notation/` mantiene pureza total de Dart (sin `flutter`, `dart:ui` ni `dart:io`).

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion y Especificacion Previa
- [x] Leer `AGENTS.md`, `plantilla_documentacion.md` y `plantilla_plan_implementacion.md`.
- [x] Redactar `PLAN`, `DOC`, `ADR 0251` y `UC-236` sin emojis.

### Paso 2: Pruebas TDD (`test/features/sheet_music/a2_us_5_7_engraving_engine_test.dart`)
- [ ] Escribir la suite completa validando alteraciones por armadura/compas, figuras y doble puntillo, beaming en `6/8`/`4/4`/`3/4` con plicas exactas hasta la barra, ligaduras intra/inter-compas, voces 1/2, acordes con segundos desplazados y test de widget/canvas determinista.

### Paso 3: Nucleo Puro de Notacion (`lib/core/notation/`)
- [ ] Implementar `MeasureAccidentalResolver` en `lib/core/notation/measure_accidental_resolver.dart`.
- [ ] Implementar `EngravingRhythmicFigure`, `EngravingTimeContext`, `BeamGroupPlanner`, `VoiceAndChordPlanner` y `TieConnectionPlan` en `lib/core/notation/engraving_rules.dart`.
- [ ] Ampliar `SmuflGlyphCodepoints` y `SmuflFontMetadata.bravuraFallback` para fusas/semifusas.

### Paso 4: Presentacion (`SmuflGlyphPathEngine` y `RealSheetMusicPainter`)
- [ ] Ampliar `SmuflGlyphPathEngine` para banderillas hasta 4, silencios hasta semifusa y segmentos de plica exactos.
- [ ] Refactorizar `RealSheetMusicPainter` para calcular `EngravedMeasureLayout` y renderizar todos los elementos de grabado con fidelidad geometrica.

### Paso 5: Verificacion, Formato y Commit
- [ ] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [ ] Ejecutar `flutter analyze --no-fatal-infos`.
- [ ] Ejecutar `flutter test test/features/sheet_music/` y `test/core/architecture/`.
- [ ] Realizar commit limpio en la rama `audit2/p5/us-5-7-motor-de-grabado-alteraciones-figuras-barras`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `52d2828` (`audit2/p5/us-5-6-tipografia-smufl-con-bravura`).
- **Mitigacion Inmediata:** Reversion de los commits de la rama `audit2/p5/us-5-7-motor-de-grabado-alteraciones-figuras-barras` sin afectar la tipografia SMuFL ni el cache estatico previos.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [ ] Codigo adherido estrictamente a `AGENTS.md` (cero emojis, Dart puro en `lib/core/notation/`, cero duplicacion de logica).
- [ ] `test/features/sheet_music/a2_us_5_7_engraving_engine_test.dart` y regresion de `test/features/sheet_music/` pasando al 100%.
- [ ] `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos` sin errores ni advertencias.
- [ ] Documentacion tecnica, ADR `0251` y Caso de Uso `236` completados.
