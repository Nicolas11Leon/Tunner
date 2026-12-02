# Plan de Implementacion: PLAN-FASE5-2026-52 - Exportador MusicXML Valido contra XSD 4.0

- **ID del Plan:** `PLAN-FASE5-2026-52`
- **Titulo de la Implementacion:** `Exportador MusicXML 4.0 Valido contra XSD (A2-US-5.2 / Historia #351)`
- **Fase del Proyecto:** `Fase 5`
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0244_musicxml_4_0_xsd_exporter.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_5_2_musicxml_4_0_exporter.md`

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Refactorizar `CanonicalMusicXmlExporter` para emitir documentos W3C MusicXML 4.0 (`<score-partwise version="4.0">`) validos frente al esquema XSD 4.0 (`xmllint --schema` y `MusicXmlXsdOfflineValidator`), resolviendo los defectos `TH-05`, `TH-09` y `TH-11` e incorporando exportacion completa multiparte para `FullSongScore`.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Orden estricto de hijos XSD 4.0 en `<score-partwise>`, `<part-list>`, `<score-part>`, `<part>`, `<measure>`, `<attributes>`, `<direction>`, `<harmony>` y `<note>`.
  - Ligaduras bidireccionales (`tie start`/`stop` y `tied start`/`stop` en `<notations>`), particion metrica en cruces de compas y subdivisiones irregulares, y grupos irregulares (`<time-modification>` + `<tuplet>`).
  - Algoritmo de estado de alteraciones por compas y altura diatonica `(staff, step, octave)` con emision explicita de `<accidental>natural</accidental>`.
  - Exportacion multiparte de `FullSongScore` con `<score-instrument>`, `<midi-instrument>`, `<clef>` real por parte, `<transpose>`, dinamicas y `<harmony>` desde `ChordTrack`.
  - Actualizacion de `test/fixtures/musicxml/musicxml_4_0.xsd` para compatibilidad estricta con `xmllint` y soporte de `<harmony>` segun MusicXML 4.0.
- **Excluido (Out-of-Scope):**
  - Modificaciones al parser de importacion `MusicXmlScoreParser` (cubierto por `A2-US-5.1`).
  - Cambios en exportadores MIDI, ABC o PDF.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Canal estable oficial
  - `package:xml`: Usado exclusivamente en pruebas/validadores (`CanonicalMusicXmlExporter` permanece 100% Pure Dart sin dependencias externas).
  - Herramienta externa de QA en Linux: `/usr/bin/xmllint` contra `test/fixtures/musicxml/musicxml_4_0.xsd`.
- **Riesgo Tecnologico:**
  - Ninguno en runtime (Pure Dart sin FFI ni dependencias de red).
  - Riesgo bajo de regresion en pruebas legacy que verificaban `version="3.1"`; se actualizan a `4.0` manteniendo retrocompatibilidad de API publica.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion Canonica Previa
- [x] Leer `AGENTS.md`, `plantilla_documentacion.md` y `plantilla_plan_implementacion.md`.
- [x] Redactar `PLAN_A2_US_5_2_musicxml_4_0_exporter.md`, `DOC_A2_US_5_2_musicxml_4_0_exporter.md`, `0244_musicxml_4_0_xsd_exporter.md` y `229_uc_musicxml_4_0_exporter.md`.

### Paso 2: Esquema XSD y Suite de Pruebas TDD
- [x] Verificar y completar `test/fixtures/musicxml/musicxml_4_0.xsd` (atributo `lang` valido para `xmllint` y definicion estandar W3C MusicXML 4.0 de `<harmony>`).
- [x] Escribir `test/features/universal_importer/a2_us_5_2_musicxml_exporter_xsd_test.dart` cubriendo ligaduras, voces/backup/forward, particion metrica, orden XSD 4.0, alteraciones con becuadro, exportacion multiparte de `FullSongScore` y validacion real con `xmllint --schema` + `MusicXmlXsdOfflineValidator`.

### Paso 3: Implementacion en Capa de Dominio (`lib/features/universal_importer/domain/`)
- [x] Implementar ordenamiento estricto XSD 4.0 en `CanonicalMusicXmlExporter`.
- [x] Implementar planificador de ligaduras y particion metrica intra-compas e inter-compas.
- [x] Implementar maquina de estados de alteraciones por `(staff, step, octave)` por compas.
- [x] Implementar `exportFullSongScore` con soporte completo de `Part`, `ClefType`, `Instrument`, `ChordTrack` (`<harmony>`), `ExpressiveNote` y `TempoMap`.

### Paso 4: Verificacion, Limpieza y Regresion
- [x] Ejecutar `dart format --output=none --set-exit-if-changed`.
- [x] Ejecutar `flutter analyze --no-fatal-infos`.
- [x] Ejecutar `flutter test test/features/universal_importer/ test/features/sheet_music/ test/golden_notation/`.
- [x] Actualizar pruebas del corpus (`notation_roundtrip_corpus_test.dart`) que ya pasen tras corregir `TH-05` y `TH-09`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** Commit base `08d3832` (`origin/qa`).
- **Mitigacion Inmediata:** Reversion de la rama `audit2/p5/us-5-2-exportador-musicxml-valido-contra-xsd-4` o `git revert` del commit de implementacion.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido estrictamente a las reglas de [AGENTS.md](../../AGENTS.md) y cero emojis en todo el repositorio.
- [x] `a2_us_5_2_musicxml_exporter_xsd_test.dart` pasando al 100% incluyendo validacion XSD 4.0 con `xmllint`.
- [x] `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-fatal-infos` y suites de pruebas de `universal_importer` y `sheet_music` pasando sin errores.
- [x] Documentacion tecnica, ADR 0244 y caso de uso 229 completos.
