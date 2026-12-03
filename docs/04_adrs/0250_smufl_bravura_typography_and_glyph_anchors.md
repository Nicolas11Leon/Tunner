# ADR 0250: Tipografia SMuFL con Fuente Oficial Bravura y Anclajes de Metadata

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 5`
- **Relacionado con:** `A2-US-5.6`, Issue `#355`, `DOC-SHEET-MUSIC-2026-56`, `UC-235`

## Contexto
El renderizador de partituras de Tunner (`SmuflGlyphPathEngine` y `RealSheetMusicPainter`) definia constantes de codepoints SMuFL 1.4 pero dibujaba cada simbolo musical (claves, cabezas de nota, corchetes, alteraciones y silencios) mediante curvas Bezier y primitivas geometricas codificadas a mano, junto con desplazamientos de anclaje empiricos.

Ese enfoque contravenia el principio de tipografia musical estandarizada de `AGENTS.md` (seccion 4.2), generaba divergencias esteticas respecto al grabado musical profesional y dificultaba escalar el repertorio de glifos SMuFL sin duplicar trazados manuales.

Se evaluaron dos alternativas:
- (a) Ampliar los trazados geometricos manuales en Dart para aproximar la apariencia de SMuFL.
- (b) Integrar la fuente tipografica oficial **Bravura** (`Bravura.otf`, licencia SIL OFL 1.1) y su archivo de metadatos metricos oficial (`bravura_metadata.json`), modelando el esquema de metadata SMuFL en Dart puro (`lib/core/notation/`) y renderizando los glifos por codepoint mediante `TextPainter` con alineacion por linea base alfabetica y anclajes derivados de `glyphsWithAnchors`, `glyphBBoxes` y `engravingDefaults`.

## Decision
Se adopta la opcion **(b)**:
1. **Assets oficiales embebidos (Offline-First):** Se incorporan `assets/fonts/Bravura.otf`, `assets/fonts/bravura_metadata.json` y `assets/fonts/OFL_Bravura.txt`, registrados en `pubspec.yaml` bajo la familia `Bravura` y los assets del paquete.
2. **Modelo de metadata en nucleo puro (`lib/core/notation/`):** Se crean `SmuflGlyphCodepoints` y `SmuflFontMetadata` sin dependencias de Flutter/UI ni I/O, incluyendo deserializacion completa de `bravura_metadata.json` y una constante `SmuflFontMetadata.bravuraFallback` con los valores oficiales exactos para los glifos base de notacion. Esto garantiza comportamiento sincrono determinista desde el primer frame y compatibilidad con pruebas unitarias sin carga asincrona previa.
3. **Renderizado por codepoint y anclajes reales en `SmuflGlyphPathEngine`:** Todos los glifos de notacion (claves `U+E050`, `U+E062`, `U+E05C`, cabezas `U+E0A2`..`U+E0A4`, puntillo `U+E1E7`, corchetes `U+E240`..`U+E243`, alteraciones `U+E260`..`U+E264`, silencios `U+E4E3`..`U+E4E7`) se renderizan a escala SMuFL (`fontSize = 4.0 * staffSpace`) usando `TextPainter` cacheado y alineacion por `TextBaseline.alphabetic`. Las plicas y corchetes se anclan mediante `stemUpSE`, `stemDownNW`, `stemUpNW` y `stemDownSW` transformados de coordenadas SMuFL Y-up a Canvas Y-down.
4. **Separacion limpia de capas:** `BravuraFontLoader` reside en `lib/features/sheet_music/presentation/smufl/` utilizando `AssetBundle` y `FontLoader` para cargar la fuente y el catalogo completo de glifos en tiempo de ejecucion.

## Consecuencias
- **Positivas:**
  - Fidelidad tipografica 100% conforme a W3C SMuFL 1.4 y Bravura, sin paths aproximados hechos a mano.
  - Conexion exacta entre cabezas de nota, plicas y corchetes en cualquier `staffSpace`.
  - Reduccion de codigo de dibujo ad-hoc y disponibilidad extensible de miles de glifos SMuFL definidos en `bravura_metadata.json`.
  - Cumplimiento estricto de `ARCH-1`: `lib/core/notation/` permanece en Dart puro y `presentation` no importa `data`.
- **Negativas / Riesgos:**
  - Incremento del tamano del bundle de assets (~869 KB de `Bravura.otf` y ~1.2 MB de `bravura_metadata.json`), mitigado por la carga asincrona del JSON completo y el uso de fallback minimo sincrono en el arranque.
  - En pruebas unitarias headless de Flutter que no cargan fuentes del bundle automaticamente, las metricas del `TextPainter` pueden usar la fuente de respaldo del motor de pruebas si no se invoca `BravuraFontLoader.loadFontIntoFlutter()`, aunque la posicion logica y los anclajes siguen siendo verificables mediante `SmuflFontMetadata` y `lastRenderedGlyphs` / `PictureRecorder`.
