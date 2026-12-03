# ADR 0247: Maquina de Estados de Alteraciones, Armaduras Modales y Tuplas PPQ 960 en ABC

- **Estado:** `Aprobado`
- **Fecha:** `2026-12-02`
- **Componentes Afectados:** `AbcScoreParser`, `CanonicalAbcExporter`, `notation_roundtrip_corpus_test.dart`
- **Historia de Usuario:** `A2-US-5.5 (Issue #354)`

---

## Contexto y Problema
El parser y exportador ABC presentaban tres defectos criticos de fidelidad notacional:
1. `AbcScoreParser` aplicaba `keyAccidentals` pero descartaba `keySignatureFifths` al instanciar `MeasureEntity`, perdiendo la armadura en exportaciones posteriores y pruebas de corpus (`P01..P08`, `P10`).
2. La resolucion de alteraciones en compas no mantenia estado por `(step, octave)` hasta la barra `|` en `AbcScoreParser`, y `CanonicalAbcExporter` nunca emitia el becuadro `=` cuando una nota natural anulaba una alteracion de la armadura (por ejemplo, Si natural en `K:F`) o un accidental previo en el mismo compas.
3. No existia soporte de grupos irregulares `(p`, `(p:q`, `(p:q:r` ni proyeccion sobre la rejilla canonica `PPQ = 960` para preservar tresillos (`320`/`640` ticks) y quintillos (`192` ticks) sin error de cuantizacion.

## Decision Arquitectonica
1. **Estado de Alteraciones por `(step, octave)` y Compas:**
   - Tanto `AbcScoreParser` como `CanonicalAbcExporter` mantienen un mapa transitorio `Map<(String step, int octave), int>` inicializado desde la armadura vigente (`keySignatureFifths`) y reiniciado en cada barra de compas `|`.
   - En exportacion, se emite `=`, `^`, `^^`, `_` o `__` unicamente cuando la alteracion de la nota difiere del estado efectivo vigente para `(step, octave)`.
2. **Propagacion Completa de Armadura y Modos en `K:`:**
   - `AbcScoreParser` calcula `fifths` y `KeyMode` (`major`, `minor`, `dorian`, `phrygian`, `lydian`, `mixolydian`, `locrian`) tanto en la cabecera `K:` como en cambios inline `[K:...]`, asignando `keySignatureFifths` en cada `MeasureEntity` y construyendo `HierarchicalScore.keyMap`.
   - `CanonicalAbcExporter` respeta `keyMap` cuando especifica un modo distinto de mayor para preservar modos en ida y vuelta (`K:Am`, `K:Ddor`, etc.).
3. **Escaner de Tuplas y Escalado Adaptativo a `PPQ = 960`:**
   - `AbcScoreParser` evalua duraciones y grupos irregulares `(p`, `(p:q`, `(p:q:r` en aritmetica racional exacta sobre `PPQ = 960` con acumulador libre de deriva.
   - Si la partitura requiere precision superior a `1/16` (por ejemplo, presencia de tuplas), emite `HierarchicalScore` con `schemaVersion = 2` y `ticksPerQuarter = 960`; si todas las duraciones son multiplos exactos de `1/16`, conserva `ticksPerQuarter = 4` para mantener compatibilidad binaria con consumidores legacy.
   - `CanonicalAbcExporter` normaliza tanto partituras `ticksPerQuarter = 4` como `960` y re-sintetiza marcadores `(3`, `(5` o `(p:q:r` para duraciones irregulares.

## Consecuencias
- Fidelidad de ida y vuelta en escalas con armadura (`P01..P08`), becuadros y persistencia por compas (`P10`), y grupos irregulares (`P18..P20`) dentro del corpus dorado.
- Cero regresiones sobre pruebas heredadas de `ticksPerQuarter = 4`.
- Cero dependencias de UI o plugins externos (Pure Dart).
