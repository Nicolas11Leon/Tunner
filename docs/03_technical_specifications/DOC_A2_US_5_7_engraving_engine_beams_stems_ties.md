# Documentacion Tecnica: Motor de Grabado Musical (A2-US-5.7)

- **ID del Documento:** `DOC-SHEET-MUSIC-2026-57`
- **Titulo Oficial:** `Motor de Grabado Musical: Alteraciones, Figuras, Barras, Plicas, Ligaduras y Voces`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-12-02`
- **Ultima Modificacion:** `2026-12-02`
- **Fase Asociada:** `Fase 5`
- **Autor / Revisor Principal:** `Equipo de Ingenieria Tunner / Arquitectura de Notacion`

---

## 1. Resumen Ejecutivo (Executive Summary)

La historia **A2-US-5.7** (Issue `#356`) implementa un motor de grabado musical canonico sobre la base tipografica SMuFL/Bravura de `A2-US-5.6`. El sistema resuelve de forma determinista y conforme a las reglas estandar de notacion occidental: (1) alteraciones conscientes de armadura y estado por compas, (2) catalogo completo de figuras ritmicas con puntillo simple y doble puntillo en rejilla legacy (`1/16`) y canonica (`PPQ = 960`), (3) agrupacion metrica de barras (`beaming`) con plicas extendidas exactamente hasta la recta inclinada u horizontal de la barra, (4) ligaduras de prolongacion intra-compas e inter-compas emparejadas por voz y altura, y (5) polifonia por voces, unificacion de plica por acorde y desplazamiento lateral de segundas.

---

## 2. Contexto del Problema y Justificacion Teorica

### 2.1 Planteamiento del Problema
Aunque `RealSheetMusicPainter` ya contaba con glifos SMuFL reales de Bravura, carecia de reglas de grabado estructural: dibujaba alteraciones literales redundantes o sin becuadro de cancelacion, ignoraba la banderilla/barra de la corchea con puntillo y el doble puntillo, agrupaba corcheas con division fija `~/ 4` (rompiendo `6/8` y compases aditivos), dejaba plicas de longitud fija atravesando o sin alcanzar barras inclinadas, conectaba ligaduras al indice adyacente sin comprobar voz ni altura, y trazaba plicas separadas para notas de un mismo acorde sin resolver colisiones de segunda.

### 2.2 Fundamento Teorico / Musical
1. **Estado de alteraciones por compas y armadura:**
   Dado `keySignatureFifths` en `[-7..7]`, la alteracion inicial de cada grado natural $s \in \{\text{C},\text{D},\text{E},\text{F},\text{G},\text{A},\text{B}\}$ sigue el orden de quintas:
   - Sostenidos ($k > 0$): primeros $k$ grados de `[F, C, G, D, A, E, B]` reciben `+1`.
   - Bemoles ($k < 0$): primeros $|k|$ grados de `[B, E, A, D, G, C, F]` reciben `-1`.
   Dentro del compas, el estado activo se indexa por `(staff, step, octave)`. Si la nota difiere del estado activo (y no es receptora de ligadura), se emite el glifo (`##`, `#`, `n`, `b`, `bb`) y se actualiza el estado activo.
2. **Figuras ritmicas y puntillos:**
   Para una figura de denominador $d \in \{1, 2, 4, 8, 16, 32, 64, 128\}$ y puntillos $p \in \{0, 1, 2\}$ en resolucion `TPQ`:
   $$\text{ticks}(d, p) = \frac{4 \cdot \text{TPQ}}{d} \cdot \frac{2^{p+1} - 1}{2^p}$$
   El numero de banderillas/barras depende exclusivamente de la figura base $d$ ($d = 8 \Rightarrow 1$, $d = 16 \Rightarrow 2$, $d = 32 \Rightarrow 3$, $d = 64 \Rightarrow 4$), independientemente de los puntillos $p$.
3. **Geometria lineal de barras (`beam`) y extension exacta de plicas:**
   Para un grupo de columnas con coordenadas horizontales de plica $x_0 < x_1 < \dots < x_{n-1}$, la linea de barra primaria se parametriza como:
   $$y_{\text{beam}}(x) = y_0 + m \cdot (x - x_0)$$
   con pendiente $m$ acotada a $[-0.32, +0.32]$ (y $m = 0$ si los extremos tienen igual altura o contorno concavo respecto a la direccion de plica). El desplazamiento vertical $y_0$ se ajusta para garantizar una longitud minima de plica de al menos $2.5\,\text{sp}$ (mas espacio adicional para barras secundarias) sobre todas las cabezas del grupo. Cada columna $j$ traza su plica exactamente desde la cabeza mas alejada de la barra hasta $(x_j, y_{\text{beam}}(x_j))$.
4. **Desplazamiento de segundas en acordes:**
   Ordenadas las notas de un acorde por `diatonicStep` ascendente:
   - Con plica arriba (`stemUp`): recorriendo de abajo hacia arriba, si la nota $i$ dista $\le 1$ semiespacio de la ultima nota en columna principal, se desplaza a la derecha de la plica en $+\left(w_{\text{head}} - t_{\text{stem}}\right)$.
   - Con plica abajo (`stemDown`): recorriendo de arriba hacia abajo, si dista $\le 1$ semiespacio, se desplaza a la izquierda en $-\left(w_{\text{head}} - t_{\text{stem}}\right)$.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos Funcionales
- **REQ-01 (Alteraciones y Armadura):** `MeasureAccidentalResolver` debe suprimir alteraciones que coinciden con `keySignatureFifths` o con el estado vigente en `(staff, step, octave)` dentro del compas, emitir becuadro (`accidentalNatural`) ante cancelaciones y reiniciar el estado en cada compas.
- **REQ-02 (Figuras y Puntillos):** `EngravingRhythmicFigure` debe reconocer redonda, blanca, negra, corchea (incluyendo corchea con puntillo con 1 barra/banderilla), semicorchea, fusa y semifusa, con 0, 1 o 2 puntillos, tanto en `ticksPerQuarter = 4` como en `ppq = 960`, tanto en notas como en silencios.
- **REQ-03 (Beaming Metrico y Plicas Exactas):** `BeamGroupPlanner` debe agrupar segun `TimeSignature.beatDurationsInTicks` (`6/8` en grupos de 3 corcheas, `4/4` y `3/4` por negra, compases aditivos por sus grupos), soportando barras secundarias continuas y fraccionadas parciales, extendiendo todas las plicas del grupo exactamente hasta la linea de barra.
- **REQ-04 (Ligaduras Intra e Inter-Compas):** `TieConnectionPlan` debe conectar cada nota con `isTied == true` a la siguiente nota de igual `(staff, voice, step, alter, octave)`, trazando arcos salientes hacia la barra derecha y arcos entrantes desde el margen izquierdo del compas receptor cuando la ligadura cruza la barra de compas.
- **REQ-05 (Voces, Acordes y Segundas):** En compases polifonicos, `voice == 1` orienta plicas arriba y `voice == 2` orienta plicas abajo; las notas simultaneas de un acorde comparten una unica plica unificada y las segundas se desplazan lateralmente sin colisionar.

### 3.2 Casos de Borde y Condiciones de Error
- **Duraciones no estandar o residuales:** Si una duracion no coincide exactamente con una figura simple o con puntillo, se descompone de forma segura tomando la figura base dominante sin lanzar excepciones.
- **Notas sin continuacion o en silencio:** Si una nota con `isTied == true` es seguida por silencio o nota distinta en el mismo compas sin continuacion de igual altura en el compas siguiente, solo enlaza cuando existe coincidencia valida (o como arco saliente al borde si es el ultimo evento de esa voz).
- **Dimensiones de canvas invalidas (`<= 0` o no finitas):** `computeEngravingLayout` retorna un layout vacio seguro y `paint()` no ejecuta trazos.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Nucleo / Notacion Pura (`lib/core/notation/`)
- `lib/core/notation/smufl_glyph_codepoints.dart`: ampliado con `flag32ndUp/Down`, `flag64thUp/Down`, `rest32nd`, `rest64th`.
- `lib/core/notation/smufl_font_metadata.dart`: ampliado en `bravuraFallback` con metricas exactas de Bravura para corchetes y silencios de 32nd/64th.
- `lib/core/notation/measure_accidental_resolver.dart`: resolucion canonica de alteraciones por compas, parser normalizado compatible con `'n'` / `'♮'` y solfeo/SPN/aleman.
- `lib/core/notation/engraving_rules.dart`: tabla de figuras, planificador metrico de barras, planificador de voces/acordes/segundas y resolutor de ligaduras intra/inter-compas en Dart puro.

### 4.2 Capa de Presentacion (`lib/features/sheet_music/presentation/`)
- `lib/features/sheet_music/presentation/smufl/smufl_glyph_path_engine.dart`: soporte para `flagCount` hasta 4, `drawStemSegment`, `drawRest` por `NoteDurationBase` y resolucion de `ticksPerQuarter`.
- `lib/features/sheet_music/presentation/real_sheet_music_painter.dart`: exposicion de `EngravedMeasureLayout` mediante `computeEngravingLayout(Size)`, renderizado de alteraciones resueltas, multiples puntillos, barras primarias/secundarias/parciales, plicas unificadas extendidas hasta la barra, ligaduras intra/inter-compas y desplazamiento de segundas y voces.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad lineal por compas:** El algoritmo de layout opera en $O(N \log N)$ sobre las $N$ notas del compas sin asignaciones dinamicas repetidas dentro del bucle de frame.
- **Integridad de cache estatica:** `_computeStaticHash()` incorpora `ticksPerQuarter`, `previousMeasureNotes` y `nextMeasureNotes`, preservando la grabacion unica en `ui.Picture` a 60/120 FPS cuando el compas estatico no cambia.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/features/sheet_music/a2_us_5_7_engraving_engine_test.dart`: valida alteraciones con armadura y estado de compas (becuadros y supresion), tabla de figuras y puntillos (corchea con puntillo, doble puntillo, blancas, redondas, semicorcheas), beaming metrico (`6/8`, `4/4`, `3/4`) con verificacion geometrica exacta de plicas tocando la barra, ligaduras intra e inter-compas, voces (`voice 1` arriba, `voice 2` abajo), unificacion de plica y desplazamiento de segundos, y widget test determinista sobre `RealSheetMusicPainter`.
- [ ] Regresion completa de `test/features/sheet_music/` y `test/core/architecture/`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Behind Bars: The Definitive Guide to Music Notation* - Elaine Gould (Faber Music, 2011).
2. *The Art of Music Engraving and Processing* - Ted Ross.
3. *Standard Music Font Layout (SMuFL) 1.4 Specification* - W3C Music Notation Community Group.
