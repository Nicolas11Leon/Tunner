# Documentacion Tecnica: ABC con Alteraciones por Compas, Armadura y Grupos Irregulares (A2-US-5.5)

- **ID del Documento:** `DOC-IMPORTER-2026-A2US55`
- **Titulo Oficial:** Maquina de Estados de Alteraciones por Compas, Propagacion de Armaduras Modales y Soporte de Grupos Irregulares sobre PPQ 960 en ABC
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5 (A2-US-5.5)`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner`

---

## 1. Resumen Ejecutivo

Esta especificacion documenta la actualizacion de `AbcScoreParser` y `CanonicalAbcExporter` en `lib/features/universal_importer/` para cumplir con las reglas semanticas del estandar ABC 2.1 respecto a: (1) emision y decodificacion de alteraciones por compas indexadas por `(step, octave)`, incluyendo el becuadro explicito `=`; (2) propagacion fiel de armaduras (`keySignatureFifths`) y modos (`KeyMode`) mediante `K:` y `[K:...]`; y (3) soporte completo de grupos irregulares (`(3`, `(3:2:3`, `(5`, etc.) sobre la rejilla canonica `PPQ = 960`.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
1. **Perdida de armadura al importar:** `AbcScoreParser` calculaba internamente las alteraciones de `K:` pero omitia asignar `keySignatureFifths` en `MeasureEntity` y `keyMap` en `HierarchicalScore`.
2. **Ausencia de persistencia intra-compas y de becuadros:** En un compas como `B =B B A` bajo `K:F`, la tercera nota `B` revertia erroneamente a `Sib4` porque el parser no registraba el estado temporal de `('B', 4)` hasta la barra `|`. Reciprocamente, `CanonicalAbcExporter` omitia el prefijo `=` para notas con `alter == 0`, convirtiendo `Si4` en `B` (interpretado como `Sib4` en `K:F`).
3. **Inexistencia de grupos irregulares:** Tokens como `(3CDE` o `(5CDEFG` eran ignorados en el parseo de notas y el exportador asumia exclusivamente una rejilla de `4` ticks por negra.

### 2.2 Fundamento Teorico / Musical
1. **Resolucion temporal en `PPQ = 960`:**
   $$\text{PPQ} = 960 = 2^6 \times 3 \times 5$$
   Para una tupla $(p:q:r)$ donde $p$ figuras ocupan el tiempo de $q$ figuras nominales aplicadas a los siguientes $r$ elementos con longitud unitaria $L = \frac{n_L}{d_L}$ y multiplicador de nota $\frac{n_m}{d_m}$:
   $$\text{ticks}_{960} = 4 \cdot 960 \cdot \frac{n_L}{d_L} \cdot \frac{n_m}{d_m} \cdot \frac{q}{p}$$
   - Tresillo de corcheas ($L=1/8$, $p=3, q=2$): $\text{ticks}_{960} = 480 \cdot \frac{2}{3} = 320$.
   - Tresillo de negras ($L=1/4$, $p=3, q=2$): $\text{ticks}_{960} = 960 \cdot \frac{2}{3} = 640$.
   - Quintillo de semicorcheas ($L=1/16$, $p=5, q=4$): $\text{ticks}_{960} = 240 \cdot \frac{4}{5} = 192$.
2. **Linea de quintas modal:**
   $$\text{fifths}(\text{tonic}, \text{mode}) = \text{clamp}\big(\text{majorFifths}(\text{tonic}) + \Delta_5(\text{mode}),\, -7,\, 7\big)$$
   con $\Delta_5 \in \{0 (\text{maj}),\, -3 (\text{min}),\, -2 (\text{dor}),\, -4 (\text{phr}),\, +1 (\text{lyd}),\, -1 (\text{mix}),\, -5 (\text{loc})\}$.

---

## 3. Especificacion Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `AbcScoreParser` debe asignar `keySignatureFifths` en cada `MeasureEntity` y construir `HierarchicalScore.keyMap` con el `KeyMode` resuelto desde `K:` y `[K:...]`.
- **REQ-02:** `AbcScoreParser` debe mantener un mapa `barAccidentals` por `(step, octave)` dentro de cada compas: una alteracion explicita (`^`, `^^`, `_`, `__`, `=`) anula la armadura o alteraciones previas de ese `(step, octave)` hasta la siguiente alteracion explicita en el mismo `(step, octave)` o hasta la barra de compas `|`.
- **REQ-03:** `CanonicalAbcExporter` debe mantener un estado de alteraciones por `(step, octave)` inicializado con la armadura del compas, emitiendo `=` cuando una nota natural difiere de la armadura o de un accidental previo del compas, y omitiendo prefijos redundantes cuando el estado ya coincide.
- **REQ-04:** `AbcScoreParser` debe decodificar `(p`, `(p:q` y `(p:q:r` (incluyendo `(3`, `(3:2:3`, `(5`) aplicando el factor `q/p` sobre las siguientes `r` notas/acordes/silencios en `PPQ = 960` sin deriva acumulada.
- **REQ-05:** `CanonicalAbcExporter` debe soportar partituras tanto con `ticksPerQuarter = 4` como `ticksPerQuarter = 960`, emitiendo marcadores `(3`, `(5` o `(p:q:r` con duraciones nominales para lograr ida y vuelta exacta.

### 3.2 Casos de Borde y Condiciones de Error
- **Octavas distintas en el mismo compas:** Una alteracion sobre `^F` (octava 4) no altera `f` (octava 5) ni `F,` (octava 3).
- **Ligaduras de expresion `(CDE)`:** Un parentesis de apertura que no va seguido inmediatamente de un digito no activa modo tupla.
- **Tuplas no exactas en 960 (ej. septillo `(7`):** Se emplea un acumulador racional `exactCursor960` para evitar perdida de ticks al finalizar el grupo irregular.
- **Valores cero en `p`, `q`, `r` o denominadores de duracion:** Se sustituyen por valores seguros positivos antes de dividir.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/features/universal_importer/domain/`)
- `CanonicalAbcExporter` permanece en Pure Dart, agregando resolucion de armadura por compas, maquina de estados `barAlterState[(step, octave)]`, emision de modos en `K:` desde `score.keyMap` cuando no es mayor, y agrupamiento de tuplas sobre ticks normalizados a `PPQ = 960`.

### 4.2 Capa de Infraestructura / Datos (`lib/features/universal_importer/data/`)
- `AbcScoreParser` implementa:
  - `_parseAbcKeySpec`: retorna `fifths`, `KeyMode` y `Map<String, String>` de alteraciones por letra.
  - Escaner secuencial de tokens por compas (`_parseNotesInBar`) con estado `(step, octave)` y maquina de tuplas `(p[:q[:r]]` en `PPQ = 960`.
  - Seleccion automatica entre salida `schemaVersion = 1` (`ticksPerQuarter = 4`) cuando todos los eventos caen en multiplos de `240` ticks, y `schemaVersion = 2` (`ticksPerQuarter = 960`) cuando existen tuplas u otras subdivisiones finas.

### 4.3 Capa de Presentacion
- No se modifica la capa de presentacion; la compatibilidad hacia atras con `ticksPerQuarter = 4` en piezas binarias se mantiene intacta.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad:** Parseo y exportacion lineales $O(N)$ sobre el numero de tokens/notas sin expresiones regulares cuadraticas ni asignaciones de buffers redundantes.
- **Precision temporal:** Error cero ($0\text{ ticks}$) en `PPQ = 960` para subdivisiones por $2, 3, 4, 5, 6, 8, 10, 12, 15, 16, 32$.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] Suite dedicada `test/features/universal_importer/a2_us_5_5_abc_accidentals_key_tuplets_test.dart`.
- [x] Habilitacion y verificacion de piezas ABC `P01..P08`, `P10`, `P18..P20` en `test/golden_notation/notation_roundtrip_corpus_test.dart`.
- [x] Ejecucion de `dart format --output=none --set-exit-if-changed`, `flutter analyze --no-fatal-infos` y `flutter test test/features/universal_importer/ test/golden_notation/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *ABC Notation Standard 2.1 (Key signatures, Accidentals, Tuplets).*
2. *Especificacion interna Tunner PPQ = 960 (`lib/core/domain/theory/timing_constants.dart`).*
3. *Documentacion de `Key` y `KeyMode` (`lib/core/domain/theory/key.dart`, `key_mode.dart`).*
