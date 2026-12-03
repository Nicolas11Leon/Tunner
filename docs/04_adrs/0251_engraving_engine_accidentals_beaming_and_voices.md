# ADR 0251: Motor de Grabado Musical (Alteraciones, Figuras, Barras, Plicas, Ligaduras y Voces)

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 5`
- **Relacionado con:** `A2-US-5.7`, Issue `#356`, `DOC-SHEET-MUSIC-2026-57`, `UC-236`

## Contexto
Con la integracion tipografica SMuFL/Bravura de `A2-US-5.6` (`ADR 0250`), los glifos individuales de notacion se renderizan con metricas reales. Sin embargo, el motor de composicion y grabado en `RealSheetMusicPainter` mantenia reglas simplificadas heredadas:
1. Las alteraciones se detectaban mediante coincidencia de cadenas (`contains('#')`, `contains('b')`) sin consultar la armadura (`keySignatureFifths`) ni mantener el estado cromatico por compas y octava, omitiendo becuadros de cancelacion y dibujando alteraciones redundantes.
2. La tabla de figuras solo contemplaba un subconjunto de duraciones legacy (negra, blanca, redonda, corchea y semicorchea simples, mas tres duraciones con puntillo), tratando la corchea con puntillo (`3` ticks legacy / `720` ticks PPQ 960) sin corchete ni barra, sin soporte para doble puntillo, fusas/semifusas ni resolucion `PPQ = 960`.
3. La agrupacion de barras (`beaming`) dividia los ticks mediante `startTick ~/ 4` sin considerar metricas compuestas (`6/8`, `9/8`, `12/8`), metricas aditivas (`3+2+2/8`), separacion por `(staff, voice)`, barras secundarias/parciales ni ajuste de longitud de plicas hasta la linea inclinada/horizontal de la barra.
4. Las ligaduras de prolongacion (`tie`) conectaban ciegamente con `notes[idx + 1]` sin validar coincidencia de altura, voz o pentagrama, e ignoraban ligaduras inter-compas.
5. Las notas simultaneas de un acorde dibujaban plicas independientes en lugar de unificar una plica comun, no desplazaban intervalos de segunda ni resolvian direcciones de plica por voz (`voice == 1` arriba, `voice == 2` abajo).

Se evaluaron dos alternativas:
- (a) Implementar estas reglas directamente dentro de `_paintStaticScore` en `RealSheetMusicPainter` mediante condicionales imperativos.
- (b) Extraer la logica pura de grabado musical en `lib/core/notation/` (`MeasureAccidentalResolver` y `EngravingRules`) en Dart puro, y proyectar en `RealSheetMusicPainter` un layout geometrico determinista (`EngravedMeasureLayout`) reutilizable tanto para renderizado Canvas como para inspeccion geometrica y futura reutilizacion desde exportadores (MusicXML/ABC/PDF).

## Decision
Se adopta la opcion **(b)**:
1. **Resolucion canonica de alteraciones por compas (`lib/core/notation/measure_accidental_resolver.dart`):**
   Se implementa `MeasureAccidentalResolver` en Dart puro siguiendo el algoritmo canonico por compas de `A2-US-5.2`: inicializa cada grado diatonico desde `keySignatureFifths` (`[-7..7]` por orden de quintas), rastrea el estado por `(staff, step, octave)` en orden cronologico dentro del compas, emite becuadros (`'n'`) cuando se cancela la armadura o una alteracion previa del compas, suprime alteraciones redundantes y omite alteraciones en notas receptoras de ligadura.
2. **Motor de reglas de grabado en Dart puro (`lib/core/notation/engraving_rules.dart`):**
   - Tabla completa de figuras y puntillos (`EngravingRhythmicFigure`) para rejilla legacy (`ticksPerQuarter = 4`) y canonica (`ppq = 960`), cubriendo de redonda a garrapatea/semifusa, puntillo simple (`dots = 1`) y doble puntillo (`dots = 2`), con asignacion correcta de `flagCount` y `beamCount` (incluyendo corchea con puntillo = 1 barra/banderilla).
   - Agrupador metrico (`EngravingTimeContext` y `BeamGroupPlanner`) derivado de `TimeSignature.toTheory().beatDurationsInTicks` (agrupando `6/8` en 2 grupos de 3 corcheas, `4/4` en 4 pulsos, `3/4` en 3 pulsos, `3+2+2/8` en grupos `[3, 2, 2]`), aislado por `(staff, voice)`, con soporte de barras secundarias continuas y barras fraccionadas parciales.
   - Planificador de voces, acordes y segundos (`VoiceAndChordPlanner`) con direccion de plica por voz en contextos polifonicos (`voice == 1` arriba, `voice == 2` abajo), unificacion de plica por acorde y desplazamiento horizontal de segundas/unisonos.
   - Resolutor de ligaduras (`TieConnectionPlan`) intra-compas e inter-compas (`previousMeasureNotes` / `nextMeasureNotes`) por coincidencia de `(staff, voice, pitch)`.
3. **Geometria determinista en `RealSheetMusicPainter`:**
   `RealSheetMusicPainter.computeEngravingLayout(Size)` genera `EngravedMeasureLayout` con coordenadas exactas de cabezas, desplazamientos de segundas, alteraciones, puntillos, plicas unificadas extendidas exactamente hasta la recta inclinada/horizontal de la barra (`y(x) = y0 + m * (x - x0)`), barras primarias/secundarias y arcos Bezier de ligaduras.

## Consecuencias
- **Positivas:**
  - Cero duplicacion de logica de alteraciones y metricas entre presentacion y nucleo de notacion (`lib/core/notation/`).
  - Cumplimiento estricto de `ARCH-1` y `AGENTS.md`: `lib/core/notation/` es 100% Dart puro sin dependencias de Flutter UI.
  - Verificacion geometrica determinista en tests unitarios y de widget sin fragilidad de rasterizacion entre plataformas.
  - Retrocompatibilidad total con llamadas existentes a `RealSheetMusicPainter` gracias a parametros opcionales (`ticksPerQuarter`, `previousMeasureNotes`, `nextMeasureNotes`).
- **Negativas / Riesgos:**
  - Mayor densidad de calculo geometrico previo al trazado; mitigado porque `RealSheetMusicPainter` solo ejecuta `computeEngravingLayout` cuando cambia el `_computeStaticHash()` de la capa estatica cacheada (`A2-US-1.6`).
