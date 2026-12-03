# Documentacion Tecnica: DOC-DOMINIO-2026-052 - Exportador MusicXML Valido contra XSD 4.0

- **ID del Documento:** `DOC-DOMINIO-2026-052`
- **Titulo Oficial:** `Exportador Canonico MusicXML 4.0 con Validacion Estricta contra Esquema XSD`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5 (Auditoria 2 - Importacion, Exportacion y Fidelidad Notacional)`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la evolucion del exportador `CanonicalMusicXmlExporter` en `lib/features/universal_importer/domain/canonical_musicxml_exporter.dart` para generar documentos **W3C MusicXML 4.0** (`<score-partwise version="4.0">`) estrictamente conformes al esquema XML Schema (`musicxml_4_0.xsd`). Se corrigen las deficiencias historicas de serializacion (`TH-05`, `TH-09`, `TH-11`): orden invalido de hijos en `<note>` y `<direction>`, emision incompleta de ligaduras (`<tie type="stop"/>` / `<tied type="stop"/>`), omision de cancelacion de alteraciones (`<accidental>natural</accidental>`), ausencia de particion metrica en cruces de compas o subdivisiones irregulares, y soporte completo de multiples partes desde `FullSongScore` (`<score-instrument>`, `<midi-instrument>`, `<clef>`, `<harmony>`, `<attributes>`, `<direction>` y `<sound>`).

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
El serializador anterior presentaba cuatro bloqueos estructurales detectados en el corpus de pruebas (`notation_roundtrip_corpus_test.dart`):
1. Emitia `<accidental>` antes de `<duration>` dentro de `<note>`, violando la secuencia estricta del XSD 4.0 (`pitch/rest -> duration -> tie -> voice -> type -> dot -> accidental -> time-modification -> staff -> notations`).
2. Emitia `<direction>` conteniendo unicamente `<sound/>` sin el elemento obligatorio `<direction-type>`.
3. Emitia unicamente `<tie type="start"/>` y `<tied type="start"/>`, omitiendo `<tie type="stop"/>` y `<tied type="stop"/>` en la nota receptora de la ligadura y sin particion metrica cuando una figura cruza la barra de compas o posee duracion compuesta no representable por una sola figura.
4. No gestionaba el estado de alteraciones por compas y altura diatonica `(staff, step, octave)`, omitiendo becuadros explicitos (`<accidental>natural</accidental>`) al cancelar alteraciones previas o de armadura, ni soportaba exportar todas las partes de `FullSongScore` con sus claves reales, instrumentos MIDI y cifrados `<harmony>`.

### 2.2 Fundamento Teorico / Musical
1. **Resolucion Temporal (`PPQ = 960` y Rejilla Legacy `1/16`):**
   - Para `FullSongScore` y `HierarchicalScore` v2 (`ticksPerQuarter == 960`), `divisions = 960` garantiza representacion entera exacta para subdivisiones binarias (`whole..128th`), puntillos (`0..2`) y grupos irregulares canonicos (`3:2`, `5:4`, `6:4`, `7:4`):
     $$\text{ticks} = \frac{4 \cdot \text{PPQ}}{d} \cdot \frac{2^{\text{dots}+1}-1}{2^{\text{dots}}} \cdot \frac{n_{\text{normal}}}{n_{\text{actual}}}$$
   - Para `HierarchicalScore` v1 (`ticksPerQuarter == 4`), se mantiene `divisions = 4` cuando todas las figuras son exactas en esa rejilla, escalando si alguna figura requiere mayor precision.
2. **Maquina de Estados de Alteraciones por Compas:**
   - Al inicio de cada compas `m`, para todo `(staff, step, octave)`, la alteracion vigente se inicializa desde la armadura `fifths in [-7..7]`:
     - Sostenidos (`fifths > 0`): orden `F, C, G, D, A, E, B`.
     - Bemoles (`fifths < 0`): orden `B, E, A, D, G, C, F`.
   - En orden cronologico (`startTick` ascendente) sobre notas no ligadas por continuacion (`tieStop == false`), si `note.alter != vigente[(staff, step, octave)]`, se emite `<accidental>` (incluyendo `natural` cuando `note.alter == 0`) y se actualiza el estado del compas.
3. **Particion Metrica de Ligaduras:**
   - Toda nota con duracion que exceda el limite del compas `measureTotalTicks` se divide en segmentos en la barra de compas con `tieStart` en el segmento saliente y `tieStop` en el segmento entrante.
   - Toda duracion dentro del compas que no corresponda a una figura simple o con `0..2` puntillos ni a un grupo irregular reconocido se descompone en una suma exacta de figuras canonicas ligadas mediante `<tie>` y `<tied>`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (Orden XSD 4.0):** Todo documento exportado por `CanonicalMusicXmlExporter` debe cumplir estrictamente la secuencia de hijos definida en `musicxml_4_0.xsd` para `<score-partwise>`, `<part-list>`, `<score-part>`, `<part>`, `<measure>`, `<attributes>`, `<direction>`, `<harmony>` y `<note>`.
- **REQ-02 (Ligaduras Bidireccionales):** Emitir `<tie type="stop"/>` / `<tie type="start"/>` (en ese orden XSD dentro de `<note>`) y sus contrapartes `<tied type="stop"/>` / `<tied type="start"/>` dentro de `<notations>`, tanto para ligaduras explicitas como para particiones metricas intra-compas e inter-compas.
- **REQ-03 (Polifonia y Flujos):** Agrupar por `(staff, voice)` dentro de cada compas emitiendo `<backup>` y `<forward>` unicamente cuando `duration > 0` (`positive-divisions > 0`), preservando acordes simultaneos con `<chord/>` antes de `<pitch>`.
- **REQ-04 (Estado de Alteraciones):** Rastrear el estado de alteraciones por `(staff, step, octave)` reiniciado en cada compas segun la armadura `fifths`, emitiendo `<accidental>natural</accidental>` en cancelaciones de alteracion previa o de armadura, y omitiendo alteraciones redundantes ya vigentes o en continuaciones ligadas.
- **REQ-05 (Exportacion Multiparte de `FullSongScore`):** Exportar todas las partes de `FullSongScore` con `<score-part>`, `<score-instrument>`, `<midi-instrument>` (canal 1..16, banco, programa GM 1..128), `<clef>` real por pentagrama (`treble`, `bass`, `alto`, `tenor`, `percussion`, `neutral`), `<transpose>`, dinamicas (`<direction-type><dynamics>`), articulaciones/slurs/letras y `<harmony>` por parte desde `ChordTrack`.

### 3.2 Casos de Borde y Condiciones de Error
- Compas vacio en `HierarchicalScore` o `FullSongScore`: se rellena con silencio de duracion total del compas para satisfacer `<measure>` no vacio.
- `FullSongScore` sin partes declaradas: se sintetiza una parte por defecto `P1` para mantener validez XSD (`<score-part>` y `<part>` minOccurs=1).
- Notas que exceden multiples compases consecutivos: division iterativa compas a compas generando ligaduras encadenadas (`start -> stop+start -> stop`).
- Identificadores de parte no conformes a `xs:ID` (ej. vacios o iniciando por digito): normalizacion determinista a formato `[A-Za-z_][A-Za-z0-9_.-]*`.
- Notas de gracia (`grace == true`): emision de `<grace/>` al inicio de `<note>` omitiendo `<duration>` conforme al XSD 4.0.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (Domain Layer)
- `lib/features/universal_importer/domain/canonical_musicxml_exporter.dart`:
  - Mantiene `exportToMusicXml(SongPackage)` y `exportScore({required HierarchicalScore score, ...})`.
  - Anade `exportFullSongScore(FullSongScore score, {Map<String, List<TheoryMeasure>>? partMeasures, Map<String, ChordTrack>? partChordTracks})` y `exportFullSong({required FullSongScore score, ...})`.
  - Pure Dart sin dependencias de Flutter UI ni E/S.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- No requiere cambios en capa de infraestructura; los consumidores (`NotationEditorMcpModule`, `UniversalMediaIoService`, `ScoreEditorController`) consumen `CanonicalMusicXmlExporter` directamente.

### 4.3 Capa de Presentacion (Presentation Layer)
- Sin cambios de UI en esta iteracion.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad Temporal:** $O(N \log N)$ por compas donde $N$ es el numero de notas del compas (ordenamiento cronologico de estado de alteraciones y particion por flujo `(staff, voice)`).
- **Memoria:** Uso de `StringBuffer` unico sin asignaciones repetitivas de arbol DOM XML en memoria durante la serializacion.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Pruebas unitarias dedicadas en `test/features/universal_importer/a2_us_5_2_musicxml_exporter_xsd_test.dart`.
- [x] Validacion real con `xmllint --noout --schema test/fixtures/musicxml/musicxml_4_0.xsd` (cuando `xmllint` esta disponible en PATH) y con `MusicXmlXsdOfflineValidator`.
- [x] Verificacion de `test/features/universal_importer/`, `test/features/sheet_music/` y `test/golden_notation/`.
- [x] Verificacion de `dart format --output=none --set-exit-if-changed` y `flutter analyze --no-fatal-infos`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *W3C MusicXML 4.0 Specification & Schema (`musicxml.xsd`).*
2. *Esquema local de validacion offline:* `test/fixtures/musicxml/musicxml_4_0.xsd`.
3. *ADR relacionado:* `docs/04_adrs/0244_musicxml_4_0_xsd_exporter.md`.
