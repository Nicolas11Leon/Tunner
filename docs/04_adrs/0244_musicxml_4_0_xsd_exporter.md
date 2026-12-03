# ADR 0244: Exportador MusicXML 4.0 Valido contra XSD con Particion Metrica y Estado de Alteraciones

- **Estado:** `Aprobado`
- **Fecha:** `2026-12-02`
- **Contexto:** La auditoria de notacion (`A2-US-0.3` / `notation_roundtrip_corpus_test.dart`) evidencio que `CanonicalMusicXmlExporter` producia XML invalido frente al esquema oficial MusicXML 4.0 XSD: emitia `<accidental>` antes de `<duration>`, `<direction>` sin `<direction-type>`, omitia `<tie type="stop"/>` y `<tied type="stop"/>`, carecia de algoritmo de cancelacion de alteraciones (becuadros) por compas, no particionaba figuras ligadas que cruzan la barra de compas o tienen duracion irregular, y no exportaba partituras multiparte de `FullSongScore` con sus claves, instrumentos y cifrados `<harmony>`.
- **Decision:**
  1. Actualizar `CanonicalMusicXmlExporter` en `lib/features/universal_importer/domain/canonical_musicxml_exporter.dart` para emitir `<score-partwise version="4.0">` respetando el orden estricto de hijos XSD 4.0 en `<score-partwise>`, `<part-list>`, `<score-part>`, `<part>`, `<measure>`, `<attributes>`, `<direction>`, `<harmony>` y `<note>`.
  2. Implementar un pre-procesador metrico determinista que divide notas que cruzan limites de compas o duraciones no representables por una sola figura en cadenas de notas ligadas (`tie start`/`stop` y `tied start`/`stop` dentro de `<notations>`), y resuelve ligaduras explicitas encadenadas intra-compas e inter-compas.
  3. Implementar una maquina de estados de alteraciones por compas indexada por `(staff, step, octave)` inicializada desde la armadura (`fifths`), emitiendo `<accidental>natural</accidental>` cuando se cancela una alteracion previa o de armadura y suprimiendo alteraciones redundantes o en continuaciones ligadas.
  4. Anadir `exportFullSongScore` para serializar todas las `Part` de `FullSongScore` con `<score-instrument>`, `<midi-instrument>`, `<clef>` real (`treble`, `bass`, `alto`, `tenor`, `percussion`, `neutral`), `<transpose>`, dinamicas y `<harmony>` desde `ChordTrack`, manteniendo compatibilidad con `exportToMusicXml` y `exportScore`.
  5. Habilitar en `test/fixtures/musicxml/musicxml_4_0.xsd` la validacion directa mediante `xmllint --schema` incluyendo el tipo complejo estandar `<harmony>`.
- **Consecuencias:**
  - Todos los documentos exportados pasan validacion XSD 4.0 estricta (tanto con `xmllint` nativo como con `MusicXmlXsdOfflineValidator`).
  - Se resuelven los defectos `TH-05`, `TH-09` y `TH-11` del corpus dorado de notacion.
  - La capa de dominio se mantiene 100% Pure Dart sin dependencias de Flutter UI ni librerias XML externas.
