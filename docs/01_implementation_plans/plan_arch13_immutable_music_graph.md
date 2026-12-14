# Plan ARCH-13: colecciones inmutables en el grafo de partitura

- **ID del Plan:** PLAN-FASE1-ARCH-2026-638
- **Título de la Implementación:** Inmutabilidad defensiva de SongPackage y HierarchicalScore
- **Fase del Proyecto:** Fase 1
- **Estado:** En implementación
- **ADR Relacionado:** [ADR-0305](../04_adrs/0305_defensive_music_collection_snapshots.md)
- **Documento Funcional Base:** [DOC-ARCH-13](../03_technical_specifications/arch13_immutable_music_graph.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Evitar que una colección mutable entregada al construir o copiar `SongPackage` o `HierarchicalScore` cambie su valor observable. Aplicar la misma garantía a las colecciones transitivas propiedad del score: `MeasureEntity`, signaturas aditivas y acordes.

### 1.2 Límites del alcance

- **Incluido:** snapshots no modificables de `SongPackage.tracks/stemScores/instrumentParts`, `HierarchicalScore.measures`, `MeasureEntity.notes/staffClefs`, `TimeSignature.additiveGroups`, `ChordTrack.entries` y `ChordSymbol.extensions/spelledNotes`; pruebas de construcción, `copyWith`, `fromMap`, igualdad y serialización.
- **Excluido:** cambiar el formato JSON/MusicXML, normalizar entidades no alcanzables desde `SongPackage`/`HierarchicalScore`, o cambiar los valores musicales.
- **Nota de límite de archivo:** `MidiScoreParser` ya excedía 700 LOC y requiere una edición para actualizar el constructor de chord track; sus rutinas puras se separan en mixins de decodificación y ensamblado para respetar el límite sin cambiar la API pública.

## 2. Dependencias y tecnología

- Se usan `List.unmodifiable` y `Map.unmodifiable` de Dart; no se agregan paquetes.
- La construcción de una entidad copia sus colecciones una vez (O(n) en cantidad de elementos). El coste ocurre fuera del callback de audio.
- Las colecciones y elementos de audio permanecen locales; no se añaden canales, Isolates ni dependencias de plataforma.
- ADR-0305 registra la decisión aceptada: snapshots defensivos; los constructores que reciben colecciones dejan de ser `const`, mientras los constructores escalares se mantienen.

## 3. Pasos

1. Registrar la decisión sobre `const` en ADR-0305.
2. Congelar las colecciones directas y transitivas al construir entidades, incluyendo `copyWith` y `fromMap`.
3. Actualizar llamadas que dependan de los constructores que dejen de ser `const`.
4. Agregar pruebas que muten la colección fuente y la colección expuesta, y comprueben `copyWith`, deserialización aislada del mapa de entrada y roundtrip JSON.
5. Ejecutar pruebas de score tree, importación MusicXML/MIDI/ABC/PDF, `flutter analyze --no-pub`, verificación de ciclos y CI.

## 4. Estrategia de rollback

- **Punto de restauración Git:** commit base de `qa` al crear la rama `codex/arch13-immutable-collections`.
- **Mitigación:** revertir el PR completo si el coste de copias o compatibilidad de constructores causa regresiones; el formato serializado no cambia.

## 5. Criterios de aceptación

- [x] Las colecciones de entrada pueden mutarse sin cambiar la entidad construida.
- [x] Las colecciones expuestas rechazan mutaciones directas, también en el grafo transitivo especificado.
- [x] `copyWith` crea snapshots seguros y conserva valores no actualizados.
- [x] `toMap`/`fromMap` conservan el esquema y los datos musicales; mutar el mapa origen no altera la entidad restaurada.
- [ ] Casos de score, importación y comparación de entidades pasan; no se crea SCC ni archivo fuente supera 700 LOC.
- [ ] ADR, especificación y UC quedan actualizados; regresión focal y análisis pasan localmente. CI completo del commit actual pendiente.
