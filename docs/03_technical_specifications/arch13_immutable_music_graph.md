# DOC-ARCH-13: inmutabilidad del grafo musical

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen ejecutivo

`SongPackage` y `HierarchicalScore` declaran sus listas/mapas como `final`, pero conservan las referencias recibidas. Quien retiene una lista de medidas o stems puede alterar un score ya publicado, invalidando igualdad, cachés, análisis concurrentes y el supuesto de snapshots estables.

Esta especificación define snapshots defensivos no modificables desde las entidades agregadas hasta sus colecciones musicales propias. El cambio no altera el esquema serializado ni el contenido de notas, medidas o stems.

## 2. Contexto y fundamento

### 2.1 Problema

Una propiedad `final List<T>` impide reasignar la referencia, pero no impide mutar la lista. El mismo alias puede permanecer en el llamador y dentro de la entidad. `copyWith` y `fromMap` también pueden exponer listas/mapas nuevos sin congelarlos.

### 2.2 Garantía requerida

Al terminar la construcción, cada colección propiedad de estas entidades es una copia superficial no modificable. Sus elementos también deben ser valores inmutables; en este grafo, `AudioTrack`, `InstrumentPartEntity`, `HierarchicalNote`, `TempoMap` y `KeyMap` contienen valores finales; los mapas/listas propios de `MeasureEntity`, `TimeSignature`, `ChordTrack` y `ChordSymbol` requieren la misma protección.

No hay cálculos DSP ni constantes acústicas nuevos. El coste de construcción es lineal respecto al tamaño de cada colección y ocurre en la creación/importación del modelo, nunca dentro del callback de audio.

## 3. Especificación funcional

### 3.1 Requerimientos

- **REQ-01:** `SongPackage.tracks`, `stemScores` e `instrumentParts` se copian y exponen como colecciones no modificables.
- **REQ-02:** `HierarchicalScore.measures` se copia y expone como lista no modificable.
- **REQ-03:** `MeasureEntity.notes` y `staffClefs`, `TimeSignature.additiveGroups`, `ChordTrack.entries`, `ChordSymbol.extensions` y `spelledNotes` tienen la misma garantía.
- **REQ-04:** Los constructores de `copyWith` y `fromMap` nunca reintroducen alias mutables.
- **REQ-05:** Igualdad, orden musical, `toMap` y `fromMap` mantienen el comportamiento y esquema actuales.

### 3.2 Casos de borde y error

- Una colección vacía usa una colección vacía no modificable.
- Una referencia fuente se muta después de construir: la entidad conserva el snapshot original.
- Una mutación directa a una colección expuesta produce `UnsupportedError`.
- Un `copyWith` que cambia una colección congela la nueva entrada; si no la cambia, los demás valores se conservan.
- `fromMap` retorna entidades seguras, aunque el mapa/lista de entrada continúe mutable.
- La regresión `immutable_music_collections_test.dart` verifica que mutar mapas/listas de entrada después de `SongPackage.fromMap`, `HierarchicalScore.fromMap` o `ChordTrack.fromJson` no cambie las entidades reconstruidas, además del roundtrip del esquema.

## 4. Diseño técnico y arquitectura

### 4.1 Dominio

Las entidades siguen siendo Dart puro. Los constructores que reciben colecciones deben hacer una copia defensiva no modificable. Las entidades se mantienen como el límite de ownership; no se altera la estructura de capas.

### 4.2 Persistencia e infraestructura

No se cambia infraestructura ni formato. Los métodos `toMap` siguen creando estructuras serializables independientes.

### 4.3 Compatibilidad de API

La copia defensiva de una colección mutable no puede implementarse en constructores `const`. ADR-0305 registra la decisión aceptada y el cambio de API; los call sites afectados se actualizan en la misma entrega.

## 5. Rendimiento

- La copia superficial consume O(n) tiempo y O(n) referencias al construir o copiar una colección.
- No hay asignaciones nuevas en loops de audio ni en render por muestra.
- Se verifica que la carga de fixtures de importación siga determinista; no se añade caché ni estado global.

## 6. Validación

- Tests de mutación de fuente y mutación directa para cada colección incluida.
- Pruebas de `copyWith`, igualdad, `toMap`/`fromMap` y roundtrip de score.
- Regresión de score tree y parsers MusicXML, MIDI, ABC y PDF.
- `MidiScoreParser` conserva su API pública y delega decodificación de tracks y ensamblado de score en mixins separados para mantener cada fuente modificada bajo el máximo de 700 LOC de CI.
- `flutter analyze --no-pub`, pruebas de arquitectura/Tarjan y CI.

## 7. Referencias

1. Dart API: `List.unmodifiable` y `Map.unmodifiable`.
2. [AGENTS.md](../../AGENTS.md), disciplina de dominio y definición de terminado.
