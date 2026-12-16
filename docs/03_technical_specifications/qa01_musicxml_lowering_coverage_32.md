# Especificación técnica: casos límite del lowering MusicXML

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-32`
- **Título Oficial:** Cobertura de fallbacks y transformaciones de `MusicXmlLowerer`
- **Estado:** `Draft`
- **Fecha de Creación:** `2026-12-15`
- **Última Modificación:** `2026-12-15`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Esta tranche amplía la validación del lowering de partituras a MusicXML 4.0 en rutas de fallback y conversión aún no ejecutadas por las pruebas de exportación. El cambio se limita a tests que ejercitan la API pública del exportador; no altera el modelo musical ni el serializador.

La cobertura objetivo incluye partituras sin compases/partes explícitas, selección de datos por instrumento, eventos de tempo y preservación de tuplets y notas que exceden el compás. Las aserciones deben verificar contenido musical y la estructura XML resultante.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV PR #1031 deja `musicxml_score_lowering.dart` en 217/287 líneas (75,6%), con 70 líneas sin ejecutar. Los casos pendientes se concentran en valores por defecto, mapas opcionales por parte, tempo map, tuplets y extensión/partición de compases.

### 2.2 Fundamento Teórico / Físico / Musical

MusicXML 4.0 representa duraciones mediante `divisions` por negra. El dominio usa PPQ 960; para mapear un evento absoluto de tempo a un compás se escala por `ppq ~/ targetDivisions`. La división de una nota que supera el compás conserva la duración total y crea ligaduras entre segmentos.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Un `HierarchicalScore` vacío genera un compás de silencio válido con las divisiones y la clave predeterminadas.
- **REQ-02:** Un `FullSongScore` sin partes crea una parte de instrumento predeterminada; un score sin medidas genera un compás de silencio.
- **REQ-03:** Los mapas `partMeasures` y `partChordTracks` prevalecen para la parte solicitada; sus ausencias o claves faltantes usan medidas y armonía globales.
- **REQ-04:** Para `HierarchicalScore`, los eventos `TempoMap` se asignan al compás que contiene su tick y se convierten a tick local; `FullSongScore` conserva el tempo inicial de sus metadatos.
- **REQ-05:** Las tuplets que caben en un compás preservan `actual-notes`/`normal-notes`; las notas que cruzan el límite se particionan con ligaduras MusicXML.

### 3.2 Casos de Borde y Condiciones de Error

- Clave de parte sin medidas dedicadas.
- Compás cuyo número no es positivo o cuya duración no es positiva.
- Tempo en tick cero, en el límite entre compases y después del último compás; `FullSongScore` sin BPM positivo.
- Tupla exacta que cabe en el compás y tupla que requiere el camino de partición.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se consumen `HierarchicalScore`, `FullSongScore`, `TheoryMeasure`, `ExpressiveNote`, `TempoMap` y `MusicalDuration` como modelos existentes, sin cambios.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No aplica. El lowering es Dart puro y no accede a archivos ni hardware.

### 4.3 Capa de Presentación (Presentation Layer)

No aplica. La salida se valida con `CanonicalMusicXmlExporter` y parseo XML en tests.

## 5. Criterios de Rendimiento y Benchmarking

Sin cambios de producción ni impacto en el render en tiempo real. Los fixtures serán pequeños y deterministas.

## 6. Plan de Pruebas y Validación (QA)

- [x] Tests de fallback vacíos para exportación jerárquica y multiparte, incluidas medidas sin notas.
- [x] Tests de selección de overrides por parte y fallback global, con métrica aditiva.
- [x] Tests de tempo en fronteras, tuplet conservada y duración que extiende la secuencia de compases.
- [x] Suite XSD focal 13/13; regresiones combinadas del exportador y parser 20/20; analyzer limpio; LCOV focal 217/287 → 285/287 (+68); `git diff --check` limpio.
- [x] CI PR #1545 y secret scan #569 aprobaron; LCOV oficial `musicxml_score_lowering.dart` 285/287 (99,30%), combinado `core/` + `features/` 73.808/82.886 (89,0476%), +70 netas frente a #1544; restan 790 líneas.
- [ ] Confirmar el delta oficial post-merge.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/universal_importer/domain/canonical_musicxml_exporter.dart`
2. `lib/features/universal_importer/domain/musicxml_score_lowering.dart`
3. MusicXML 4.0, `divisions`, `time-modification`, `tie` y `<tied>`.
4. LCOV post-merge de CI #1544.
