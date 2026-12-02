# Documentacion Tecnica: A2-US-3.2 Interval, Key con Modos y Scale con Deletreo Diatonico

## Metadatos del Documento

- **ID del Documento:** `DOC-THEORY-2026-332`
- **Título Oficial:** Nucleo de Teoria Musical Pura: `Interval`, `Key` con Modos Diatonicos/Menores y `Scale` con Deletreo Diatonico Contextual
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Última Modificación:** `2026-12-02`
- **Fase Asociada:** `Fase 3 (P3 - Nucleo de Teoria Musical)`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación extiende el núcleo de teoría musical pura en `lib/core/domain/theory/` incorporando las entidades inmutables `Interval`, `Key` y `Scale` sobre el sistema de alturas ortográficas `SpelledPitch` y `PitchStep` introducido en A2-US-3.1, y reutilizando el enum canónico `KeyMode` definido en `key_map.dart`.

El diseño erradica el deletreo cromático dependiente de tablas fijas de sostenidos en contextos tonales con bemoles o dobles alteraciones (por ejemplo `Cb` mayor, `F#` mayor y `G#` menor armónica), garantizando que toda escala y toda nota deletreada en una tonalidad respeten las leyes aritméticas del deletreo diatónico y la línea de quintas sin tablas hardcodeadas.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Tras A2-US-3.1 (`SpelledPitch` y `PitchConverter`) y A2-US-3.4 (`KeyMode`, `KeyChange`, `KeyMap`), el núcleo de teoría musical carecía aún de abstracciones formales para intervalos armónicos/melódicos, tonalidades modales y escalas con ortografía contextual:

1. **Inexistencia de `Interval`, `Key` y `Scale` en dominio puro:** No existía un modelo tipado de intervalo con distancia diatónica y cromática, calidad (`P`, `M`, `m`, `A`, `d`, `AA`, `dd`), inversión ni aritmética de transposición sobre `SpelledPitch`.
2. **Deletreo cromatico dependiente de tablas fijas:** `SpelledPitch.fromMidi` y `PitchConverter.midiToSpn` operan sin contexto tonal usando plantillas fijas (`_sharpChromaticTemplate` / `_flatChromaticTemplate`) incapaces de producir `Cb`, `Fb`, `E#`, `B#` o dobles alteraciones como `F##` en `G#` menor armónica.
3. **Resolución incompleta de tónicas modales en `KeyChange.tonicName`:** `key_map.dart` mantenía tablas estáticas limitadas a mayor y menor, devolviendo la tónica mayor incluso para modos `dorian`, `phrygian`, `lydian`, `mixolydian` y `locrian`.

### 2.2 Fundamento Teórico / Físico / Musical

Toda la formulación matemática opera en Dart puro con aritmética entera exacta $O(1)$:

1. **Representación vectorial y aritmética de `Interval`:**
   Un intervalo dirigido se representa como un par ordenado en el grupo abeliano $\mathbb{Z} \times \mathbb{Z}$:
   $$I = (\Delta d, \Delta s)$$
   donde $\Delta d \in \mathbb{Z}$ es el desplazamiento en pasos diatónicos (unísono = `0`, segunda = `1`, ..., octava = `7`, negativos para intervalos descendentes) y $\Delta s \in \mathbb{Z}$ es el desplazamiento en semitonos 12-EDO.
   - Suma, resta e inversión de dirección:
     $$I_1 \pm I_2 = (\Delta d_1 \pm \Delta d_2,\; \Delta s_1 \pm \Delta s_2), \qquad -I = (-\Delta d, -\Delta s)$$
   - Transposición de `SpelledPitch` $p$ por $I = (\Delta d, \Delta s)$:
     $$d_{\text{target}} = \text{diatonicStep}(p) + \Delta d, \qquad o_{\text{target}} = \left\lfloor \frac{d_{\text{target}}}{7} \right\rfloor$$
     $$\text{letter}_{\text{target}} = d_{\text{target}} \bmod 7, \qquad \text{alter}_{\text{target}} = (\text{midi}(p) + \Delta s) - \left((o_{\text{target}} + 1) \cdot 12 + s(\text{letter}_{\text{target}})\right)$$
   - Calidad intervalar sobre la magnitud sin signo $(u_d, u_s)$:
     Con $k_{\text{oct}} = \lfloor u_d / 7 \rfloor$, $r_d = u_d \bmod 7 \in \{0..6\}$ y línea base mayor/justa $B = [0, 2, 4, 5, 7, 9, 11]$:
     $$\delta = u_s - (k_{\text{oct}} \cdot 12 + B[r_d])$$
     Para grados justos ($r_d \in \{0, 3, 4\}$): $\delta \in \{-2, -1, 0, +1, +2\} \mapsto \{\text{dd}, \text{d}, \text{P}, \text{A}, \text{AA}\}$.
     Para grados imperfectos ($r_d \in \{1, 2, 5, 6\}$): $\delta \in \{-3, -2, -1, 0, +1, +2\} \mapsto \{\text{dd}, \text{d}, \text{m}, \text{M}, \text{A}, \text{AA}\}$.
   - Inversión armónica dentro del menor múltiplo de octava envolvente $m = \max(1, \lceil u_d / 7 \rceil)$:
     $$\text{inv}(u_d, u_s) = (7m - u_d,\; 12m - u_s)$$
     preservando el signo original para intervalos descendentes.

2. **Línea de quintas y armadura (`fifths`) en `Key(tonic, mode)`:**
   Sea la coordenada natural en la línea de quintas $\text{naturalFifths}(\text{step})$:
   $$\text{naturalFifths}: \text{F} \mapsto -1,\; \text{C} \mapsto 0,\; \text{G} \mapsto 1,\; \text{D} \mapsto 2,\; \text{A} \mapsto 3,\; \text{E} \mapsto 4,\; \text{B} \mapsto 5$$
   Cada alteración de $+1$ semitono desplaza $+7$ quintas en la espiral tonal:
   $$q(\text{tonic}) = \text{naturalFifths}(\text{tonic.step}) + 7 \cdot \text{tonic.alter}$$
   Con desplazamiento modal $\Delta_5(\text{mode})$ respecto al modo mayor (jónico):
   $$\Delta_5 = \{\text{lydian}: +1,\; \text{major}: 0,\; \text{mixolydian}: -1,\; \text{dorian}: -2,\; \text{minor}: -3,\; \text{phrygian}: -4,\; \text{locrian}: -5,\; \text{harmonicMinor}: -3,\; \text{melodicMinor}: -3\}$$
   La armadura de clave viene dada por:
   $$\text{fifths}(\text{tonic}, \text{mode}) = q(\text{tonic}) + \Delta_5(\text{mode})$$
   Y su inversa exacta (`Key.fromFifths`):
   $$q = \text{fifths} - \Delta_5(\text{mode}), \qquad \text{alter} = \left\lfloor \frac{q + 1}{7} \right\rfloor, \qquad r = ((q + 1) \bmod 7) - 1 \in [-1, 5]$$

3. **Deletreo diatónico de `Scale` y `Key.spell(pitchClass)`:**
   Dado el índice diatónico de tónica $\text{tonicLetter} \in [0, 6]$, para cada grado $g \in \{0..6\}$ con desplazamiento de semitonos $S_{\text{mode}}[g]$:
   $$\text{letter} = (\text{tonicLetter} + g) \bmod 7$$
   $$\text{alter} = \text{semitones} - \text{semitonosNaturales}(\text{letter})$$
   En términos absolutos con acarreo de octava sobre `SpelledPitch`:
   $$\text{rawDiatonic} = \text{diatonicStep}(\text{tonic}) + g, \qquad o = \left\lfloor \frac{\text{rawDiatonic}}{7} \right\rfloor, \qquad \text{step} = \text{fromDiatonicIndex}(\text{rawDiatonic})$$
   $$\text{alter} = (\text{midi}(\text{tonic}) + S_{\text{mode}}[g]) - \left((o + 1) \cdot 12 + s(\text{step})\right)$$
   Para notas cromáticas fuera de la escala en `Key.spell(pitchClass)`, se selecciona el deletreo $(step, alter)$ con menor distancia $|q(step, alter) - c_{\text{key}}|$ al centro tonal de la armadura ($c_{\text{key}} = \text{fifths} + 2$), desempatando por menor $|\text{alter}|$ y signo de `fifths`.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** `Interval(diatonicSteps, semitones)` debe exponer `quality` (`IntervalQuality`: `P`, `M`, `m`, `A`, `d`, `AA`, `dd`), `inverted()`, operadores `+`, `-`, unario `-`, `between(a, b)`, `fromQuality(quality, number)` y `transpose(SpelledPitch)`.
- **REQ-02:** `Key(tonic, mode)` debe soportar los 7 modos diatónicos (`major`, `dorian`, `phrygian`, `lydian`, `mixolydian`, `minor`, `locrian`) más `harmonicMinor` y `melodicMinor`, calcular `fifths`, `transpose(Interval)` y `spell(pitchClass)` / `spellMidi(midi)` respetando el contexto tonal.
- **REQ-03:** `Scale` construida sobre `Key` o `SpelledPitch` debe generar los 7 grados diatónicos mediante `letter = (tonicLetter + degree) mod 7` y `alter = semitones - semitonosNaturales(letter)`, soportando las 30 tonalidades estándar en los 9 modos (270 escalas) con `alter` válido en `[-2, +2]`.
- **REQ-04:** `KeyMode` y `KeyChange` en `key_map.dart` deben reutilizarse sin duplicar símbolos ni colisiones en `theory.dart`, corrigiendo `KeyChange.tonicName` para modos eclesiásticos.

### 3.2 Casos de Borde y Condiciones de Error

- **Transposición fuera de rango MIDI o alteración > 2:** `Interval.transpose` delega en el constructor estricto de `SpelledPitch`, lanzando `RangeError` si `alter` excede `[-2, 2]` o `midi` excede `[0, 127]`.
- **Calidad intervalar imposible:** `Interval.fromQuality` rechaza combinaciones imposibles (ej. quinta mayor `M5`, tercera justa `P3`, número `0`) con `ArgumentError`.
- **Intervalos descendentes y unísono aumentado descendente:** `Interval(0, -1)` representa unísono aumentado descendente (`-A1`), manteniendo `a.transpose(Interval.between(a, b)) == b` para todo par `(a, b)`.
- **Tonalidades límite con bemoles y doble alteración:** `Cb` mayor (`Cb, Db, Eb, Fb, Gb, Ab, Bb`), `F#` mayor (`F#, G#, A#, B, C#, D#, E#`), `G#` menor armónica (`G#, A#, B, C#, D#, E, F##`), `Cb` locria (`Cb..Bbb`) y `A#` lidia (`A#..G##`).

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Ubicación: `lib/core/domain/theory/` (Pure Dart, cero dependencias de Flutter, UI, `dart:io`, `dart:isolate` ni `features/`):

- `interval.dart`: Enum `IntervalQuality` (`dd`, `d`, `m`, `P`, `M`, `A`, `AA`), clase inmutable `Interval` y extensión `SpelledPitchIntervalExtension`.
- `key_mode.dart`: Enum `KeyMode` (extraído para mantener un DAG estricto sin ciclos con `key_map.dart`, preservando alias `ionian` y `aeolian`) y extensión `KeyModeTheoryExtension`.
- `key.dart`: Clase inmutable `Key` con cálculo algebraico de `fifths`, `fromFifths`, `transpose(Interval)`, `spell(pitchClass)` y `spellMidi(midi)`.
- `scale.dart`: Clase inmutable `Scale` construida sobre `Key` / `SpelledPitch` con deletreo diatónico modular y generación ascendente/descendente.
- `key_map.dart`: Reexportación de `KeyMode` y delegación de `KeyChange.tonicName` / `KeyChange.toKey` a `Key.fromFifths`.
- `theory.dart`: Exportación unificada de `interval.dart`, `key.dart` y `scale.dart`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No requiere cambios en capa de infraestructura ni FFI; `KeyChange` mantiene su contrato JSON compatible con `KeyMap`.

### 4.3 Capa de Presentación (Presentation Layer)

Las vistas Flutter que importan simultáneamente `package:flutter/material.dart` y `theory.dart` (`chord_analyzer_modal.dart`, `universal_master_keyboard_widget.dart`, `production_acoustic_lab_workspace_view.dart`) aplican `hide Key` en su import de `theory.dart` para evitar colisión nominal con `flutter/foundation` `Key`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** Todas las operaciones de `Interval`, `Key` y `Scale` ejecutan en tiempo constante $O(1)$ (o $O(7)$ fijo para construcción de escala) sin E/S, sin bucles de espera y con asignación mínima.
- **Consumo de Memoria:** Value objects inmutables sin estado mutable compartido.
- **Pureza Arquitectónica:** Validado con `test/core/architecture/` y `flutter analyze --no-pub` con 0 issues.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Pruebas de reproducción de defectos y matriz completa **30 tonalidades x 9 modos (270 escalas)** en `test/core/domain/theory/a2_us_3_2_interval_key_scale_test.dart`.
- [x] Verificación de `flutter analyze --no-pub` con 0 issues.
- [x] Ejecución de `flutter test --no-pub test/core/domain/theory/ test/core/architecture/`.

---

## 7. Referencias Técnicas y Bibliografía

1. *Representación de alturas ortográficas `SpelledPitch` (A2-US-3.1) - `DOC_A2_US_3_1_spelled_pitch_and_canonical_converter.md`.*
2. *Especificación estándar MusicXML 4.0 (`<fifths>`, `<mode>`, `<alter>`, `<step>`).*
3. *Teoría algebraica de la línea de quintas y deletreo tonal (Temperley, D. - The Cognition of Basic Musical Structures).*
